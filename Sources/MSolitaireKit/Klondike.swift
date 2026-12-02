// Klondike.swift — 클론다이크: 1장/3장 넘기기, 무제한 재순환, 표준 점수.

import Foundation

public final class Klondike: BaseGame {
    public var drawCount: Int { options.klondikeDraw == 3 ? 3 : 1 }

    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        piles.append(Pile(PileID(.stock, 0)))
        piles.append(Pile(PileID(.waste, 0)))
        for i in 0..<4 { piles.append(Pile(PileID(.foundation, i))) }
        for i in 0..<7 { piles.append(Pile(PileID(.tableau, i))) }
        super.init(kind: .klondike, piles: piles, options: options, seed: seed)
        deal()
    }

    private func deal() {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        var index = 0
        for column in 0..<7 {
            for row in 0...column {
                var card = deck[index]
                index += 1
                card.isFaceUp = (row == column)
                piles[2 + 4 + column].cards.append(card)
            }
        }
        var stock = Array(deck[index...])
        for i in stock.indices { stock[i].isFaceUp = false }
        setCards(PileID(.stock, 0), stock)
        score = 0
        moves = 0
        passes = 0
        status = .playing
    }

    private var tableauIDs: [PileID] { (0..<7).map { PileID(.tableau, $0) } }
    private var foundationIDs: [PileID] { (0..<4).map { PileID(.foundation, $0) } }
    private var wasteID: PileID { PileID(.waste, 0) }
    private var stockID: PileID { PileID(.stock, 0) }

    // MARK: 스톡

    public override func drawFromStock() {
        guard status == .playing else { return }
        lastMove = nil
        let stock = pile(stockID)
        if stock.isEmpty {
            let waste = pile(wasteID)
            guard !waste.isEmpty else { return }
            let recycled = waste.reversed().map { card -> Card in
                var c = card
                c.isFaceUp = false
                return c
            }
            setCards(stockID, recycled)
            setCards(wasteID, [])
            passes += 1
            score -= (drawCount == 3) ? 20 : 0
            moves += 1
            started = true
            refreshStatus()
            return
        }
        let take = min(drawCount, stock.count)
        var drawn = Array(stock.suffix(take))
        for i in drawn.indices { drawn[i].isFaceUp = true }
        var remaining = stock
        remaining.removeLast(take)
        setCards(stockID, remaining)
        addCards(drawn, to: wasteID)
        moves += 1
        started = true
        refreshStatus()
    }

    // MARK: 선택·이동

    public override func movableRun(from id: PileID, at index: Int) -> [Card]? {
        let cards = pile(id)
        guard cards.indices.contains(index) else { return nil }
        switch id.kind {
        case .waste, .foundation:
            return index == cards.count - 1 ? [cards[index]] : nil
        case .tableau:
            guard cards[index].isFaceUp else { return nil }
            var run: [Card] = [cards[index]]
            var i = index + 1
            while i < cards.count {
                let prev = run[run.count - 1]
                let next = cards[i]
                guard next.isFaceUp,
                      next.rank.rawValue == prev.rank.rawValue - 1,
                      next.isRed != prev.isRed else { return nil }
                run.append(next)
                i += 1
            }
            return run
        default:
            return nil
        }
    }

    public override func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool {
        guard let first = cards.first, !cards.isEmpty else { return false }
        if to.kind == .foundation {
            guard cards.count == 1 else { return false }
            return canPlaceOnFoundation(first, to)
        }
        if to.kind == .tableau {
            guard from.kind != .tableau || from != to else { return false }
            return canPlaceOnTableau(first, to)
        }
        return false
    }

    @discardableResult
    public override func performMove(from: PileID, at index: Int, to: PileID) -> Bool {
        guard status == .playing,
              let run = movableRun(from: from, at: index),
              canDrop(run, from: from, to: to) else { return false }
        recordMove(from: from, at: index, count: run.count, to: to)
        let removed = removeCards(from, startingAt: index, count: run.count)
        addCards(removed, to: to)

        var delta = 0
        if to.kind == .foundation {
            delta += 10
        } else if to.kind == .tableau {
            delta += (from.kind == .waste) ? 5 : 0
            if from.kind == .foundation { delta -= 15 }
        }
        if from.kind == .tableau, topCard(from)?.isFaceUp == false {
            flipTop(from)
            delta += 5
        }
        registerMove(score: delta)
        refreshStatus()
        return true
    }

    public override func autoMoveTarget(from: PileID, at index: Int) -> PileID? {
        guard let run = movableRun(from: from, at: index) else { return nil }
        // 1) 파운데이션
        for f in foundationIDs where canDrop(run, from: from, to: f) { return f }
        // 2) 열: 빈 열로 옮겨 원래 열을 비우는 경우, 또는 뒷면을 드러내는 경우만
        for t in tableauIDs where t != from && canDrop(run, from: from, to: t) {
            if isEmpty(t) { return t }
            if from.kind == .tableau, index > 0, !pile(from)[index - 1].isFaceUp { return t }
        }
        // 3) 열의 맨 위 카드를 비어 있지 않은 열로
        if from.kind == .tableau {
            for t in tableauIDs where t != from && !isEmpty(t) && canDrop(run, from: from, to: t) {
                return t
            }
        }
        return nil
    }

    // MARK: 힌트

    public override func hint() -> Hint? {
        var candidates: [HintCandidate] = []

        // 1) 파운데이션
        if let top = topCard(wasteID),
           let f = foundationIDs.first(where: { canDrop([top], from: wasteID, to: $0) }) {
            candidates.append(HintCandidate(
                hint: Hint(action: .move, from: wasteID, to: f,
                           cardIndex: pile(wasteID).count - 1),
                score: 1000, cardID: top.id))
        }
        for t in tableauIDs {
            let cards = pile(t)
            guard let last = cards.indices.last,
                  let f = foundationIDs.first(where: { canDrop([cards[last]], from: t, to: $0) })
            else { continue }
            candidates.append(HintCandidate(
                hint: Hint(action: .move, from: t, to: f, cardIndex: last),
                score: 1000, cardID: cards[last].id))
        }

        // 2) 웨이스트 → 열. 빈 열에 묻는 것보다 기존 열에 붙이는 편이 낫다.
        if let top = topCard(wasteID) {
            for dest in tableauIDs where canDrop([top], from: wasteID, to: dest) {
                candidates.append(HintCandidate(
                    hint: Hint(action: .move, from: wasteID, to: dest,
                               cardIndex: pile(wasteID).count - 1),
                    score: isEmpty(dest) ? 700 : 800, cardID: top.id))
            }
        }

        // 3) 열 → 열. 뒷면 공개·열 비우기를 우선하고, 순수 재배치는 뒤로 둔다.
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                let reveals = i > 0 && !cards[i - 1].isFaceUp
                for dest in tableauIDs where dest != t && canDrop(run, from: t, to: dest) {
                    // 열 전체를 빈 열로: 빈 열만 자리를 바꾸는 무진전 수.
                    if i == 0 && isEmpty(dest) { continue }
                    let score: Int
                    if reveals || (i == 0 && !isEmpty(dest)) {
                        score = 600
                    } else if isEmpty(dest) {
                        score = 300
                    } else {
                        score = 100
                    }
                    candidates.append(HintCandidate(
                        hint: Hint(action: .move, from: t, to: dest, cardIndex: i),
                        score: score, cardID: cards[i].id))
                }
                if i == cards.count - 1 { break }
            }
        }

        if let best = bestCandidate(candidates) { return best.hint }
        if !isEmpty(stockID) || !isEmpty(wasteID) {
            return Hint(action: .stock, from: stockID)
        }
        return Hint(action: .none)
    }

    /// 법적으로 둘 수 있는 수가 있는지. 순수 재배치도 해법의 일부가 될 수 있으므로
    /// 진행 여부를 따지지 않고, 열 전체를 빈 열로 옮기는 무진전 수만 뺀다.
    private func hasLegalMove() -> Bool {
        if let top = topCard(wasteID) {
            if foundationIDs.contains(where: { canDrop([top], from: wasteID, to: $0) }) { return true }
            if tableauIDs.contains(where: { canDrop([top], from: wasteID, to: $0) }) { return true }
        }
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                if run.count == 1,
                   foundationIDs.contains(where: { canDrop(run, from: t, to: $0) }) { return true }
                for dest in tableauIDs where dest != t && canDrop(run, from: t, to: dest) {
                    if i == 0 && isEmpty(dest) { continue }
                    return true
                }
                if i == cards.count - 1 { break }
            }
        }
        return false
    }

    /// 스톡이 빈 뒤 다음 순환에서 새로 드러날 웨이스트 top에 쓸 수 있는 수가 있는지.
    private func stockCycleHasLegalMove() -> Bool {
        var virtualStock = Array(pile(wasteID).reversed())
        while !virtualStock.isEmpty {
            let take = min(drawCount, virtualStock.count)
            let drawn = Array(virtualStock.suffix(take))
            virtualStock.removeLast(take)
            guard let top = drawn.last else { break }
            if foundationIDs.contains(where: { canDrop([top], from: wasteID, to: $0) }) { return true }
            if tableauIDs.contains(where: { canDrop([top], from: wasteID, to: $0) }) { return true }
        }
        return false
    }

    public override func refreshStatus() {
        if foundationIDs.allSatisfy({ pile($0).count == 13 }) {
            status = .won
            return
        }
        guard status == .playing, isEmpty(stockID) else { return }
        if hasLegalMove() { return }
        // 웨이스트가 남아 있으면 다음 순환에서 top이 될 카드까지 확인한다.
        if !isEmpty(wasteID), stockCycleHasLegalMove() { return }
        status = .lost
    }
}
