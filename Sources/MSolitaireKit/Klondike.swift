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
        // 1) 파운데이션으로
        for t in tableauIDs {
            let cards = pile(t)
            if let last = cards.indices.last, canDrop([cards[last]], from: t, to: foundationTarget(for: cards[last]) ?? PileID(.foundation, 0)) {
                if let f = foundationIDs.first(where: { canDrop([cards[last]], from: t, to: $0) }) {
                    return Hint(action: .move, from: t, to: f, cardIndex: last)
                }
            }
        }
        if let top = topCard(wasteID), let f = foundationIDs.first(where: { canDrop([top], from: wasteID, to: $0) }) {
            return Hint(action: .move, from: wasteID, to: f, cardIndex: pile(wasteID).count - 1)
        }
        // 2) 웨이스트 → 열
        if let top = topCard(wasteID) {
            for t in tableauIDs where canDrop([top], from: wasteID, to: t) {
                return Hint(action: .move, from: wasteID, to: t, cardIndex: pile(wasteID).count - 1)
            }
        }
        // 3) 열 → 열 (뒷면을 드러내거나 빈 열을 만드는 수)
        for t in tableauIDs {
            let cards = pile(t)
            guard let last = cards.indices.last else { continue }
            for i in cards.indices.reversed() where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t && canDrop(run, from: t, to: dest) {
                    if isEmpty(dest) || (i > 0 && !cards[i - 1].isFaceUp) {
                        return Hint(action: .move, from: t, to: dest, cardIndex: i)
                    }
                }
                if i == last { break }
            }
        }
        // 4) 스톡
        if !isEmpty(stockID) || !isEmpty(wasteID) {
            return Hint(action: .stock, from: stockID)
        }
        return Hint(action: .none)
    }

    private func foundationTarget(for card: Card) -> PileID? {
        foundationIDs.first { canPlaceOnFoundation(card, $0) }
    }

    public override func refreshStatus() {
        if foundationIDs.allSatisfy({ pile($0).count == 13 }) {
            status = .won
        }
    }
}
