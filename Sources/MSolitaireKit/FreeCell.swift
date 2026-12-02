// FreeCell.swift — 프리셀 4칸, 8열, 슈퍼무브.

import Foundation

public final class FreeCell: BaseGame {
    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        for i in 0..<4 { piles.append(Pile(PileID(.foundation, i))) }
        for i in 0..<4 { piles.append(Pile(PileID(.freeCell, i))) }
        for i in 0..<8 { piles.append(Pile(PileID(.tableau, i))) }
        super.init(kind: .freeCell, piles: piles, options: options, seed: seed)
        deal()
    }

    private func deal() {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        for (i, card) in deck.enumerated() {
            piles[8 + (i % 8)].cards.append(card)
        }
        score = 0
        moves = 0
        status = .playing
    }

    private var tableauIDs: [PileID] { (0..<8).map { PileID(.tableau, $0) } }
    private var foundationIDs: [PileID] { (0..<4).map { PileID(.foundation, $0) } }
    private var cellIDs: [PileID] { (0..<4).map { PileID(.freeCell, $0) } }

    public var emptyCells: Int { cellIDs.filter { isEmpty($0) }.count }
    public var emptyColumns: Int { tableauIDs.filter { isEmpty($0) }.count }

    // MARK: 선택·이동

    public override func movableRun(from id: PileID, at index: Int) -> [Card]? {
        let cards = pile(id)
        guard cards.indices.contains(index) else { return nil }
        switch id.kind {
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
        case .freeCell, .foundation:
            return index == cards.count - 1 ? [cards[index]] : nil
        default:
            return nil
        }
    }

    private func capacity(to destination: PileID) -> Int {
        let cells = emptyCells + 1
        var columns = emptyColumns
        if destination.kind == .tableau, isEmpty(destination), columns > 0 {
            columns -= 1
        }
        return cells * (1 << min(columns, 10))
    }

    public override func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool {
        guard let first = cards.first, !cards.isEmpty else { return false }
        switch to.kind {
        case .foundation:
            return cards.count == 1 && canPlaceOnFoundation(first, to)
        case .freeCell:
            return cards.count == 1 && isEmpty(to)
        case .tableau:
            guard from != to else { return false }
            // 프리셀은 빈 열에 아무 카드나 놓을 수 있다.
            if !isEmpty(to), !canPlaceOnTableau(first, to) { return false }
            return cards.count <= capacity(to: to)
        default:
            return false
        }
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
        if to.kind == .foundation { delta += 10 }
        if from.kind == .foundation { delta -= 10 }
        registerMove(score: delta)
        refreshStatus()
        return true
    }

    public override func autoMoveTarget(from: PileID, at index: Int) -> PileID? {
        guard let run = movableRun(from: from, at: index) else { return nil }
        for f in foundationIDs where canDrop(run, from: from, to: f) { return f }
        if from.kind == .tableau, run.count == 1 {
            for c in cellIDs where canDrop(run, from: from, to: c) { return c }
        }
        for t in tableauIDs where t != from && canDrop(run, from: from, to: t) {
            if !isEmpty(t) { return t }
        }
        return nil
    }

    // MARK: 힌트

    public override func hint() -> Hint? {
        var candidates: [HintCandidate] = []

        // 1) 파운데이션. 프리셀을 비우는 쪽을 먼저 본다.
        for c in cellIDs {
            guard let top = topCard(c),
                  let f = foundationIDs.first(where: { canDrop([top], from: c, to: $0) })
            else { continue }
            candidates.append(HintCandidate(
                hint: Hint(action: .move, from: c, to: f, cardIndex: pile(c).count - 1),
                score: 1000, cardID: top.id))
        }
        for t in tableauIDs {
            guard let top = topCard(t),
                  let f = foundationIDs.first(where: { canDrop([top], from: t, to: $0) })
            else { continue }
            candidates.append(HintCandidate(
                hint: Hint(action: .move, from: t, to: f, cardIndex: pile(t).count - 1),
                score: 1000, cardID: top.id))
        }

        // 2) 열을 비우는 수 / 프리셀 → 빈 열 / 열 정리 / 프리셀
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t && canDrop(run, from: t, to: dest) {
                    // 열 전체를 빈 열로: 빈 열만 자리를 바꾸는 무진전 수.
                    if i == 0 && isEmpty(dest) { continue }
                    let score: Int
                    if i == 0 {
                        score = 800
                    } else if !isEmpty(dest) {
                        score = 300 + run.count
                    } else {
                        score = 50
                    }
                    candidates.append(HintCandidate(
                        hint: Hint(action: .move, from: t, to: dest, cardIndex: i),
                        score: score, cardID: cards[i].id))
                }
                if i == cards.count - 1 { break }
            }
        }
        for c in cellIDs {
            guard let top = topCard(c) else { continue }
            if let dest = tableauIDs.first(where: { isEmpty($0) && canDrop([top], from: c, to: $0) }) {
                candidates.append(HintCandidate(
                    hint: Hint(action: .move, from: c, to: dest, cardIndex: pile(c).count - 1),
                    score: 700, cardID: top.id))
            }
            for dest in tableauIDs where !isEmpty(dest) && canDrop([top], from: c, to: dest) {
                candidates.append(HintCandidate(
                    hint: Hint(action: .move, from: c, to: dest, cardIndex: pile(c).count - 1),
                    score: 400, cardID: top.id))
            }
        }
        for t in tableauIDs where !isEmpty(t) {
            let cards = pile(t)
            guard let last = cards.indices.last else { continue }
            for c in cellIDs where canDrop([cards[last]], from: t, to: c) {
                candidates.append(HintCandidate(
                    hint: Hint(action: .move, from: t, to: c, cardIndex: last),
                    score: 100, cardID: cards[last].id))
            }
        }

        return bestCandidate(candidates)?.hint ?? Hint(action: .none)
    }

    /// 진행되는 수가 하나라도 있는지. 열 전체를 빈 열로 옮기는 무진전 수는 뺀다.
    private func hasAnyMove() -> Bool {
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
                if i == cards.count - 1,
                   cellIDs.contains(where: { canDrop([cards[i]], from: t, to: $0) }) { return true }
                if i == cards.count - 1 { break }
            }
        }
        for c in cellIDs {
            guard let top = topCard(c) else { continue }
            if foundationIDs.contains(where: { canDrop([top], from: c, to: $0) }) { return true }
            if tableauIDs.contains(where: { canDrop([top], from: c, to: $0) }) { return true }
        }
        // 파운데이션 → 열/프리셀도 법적 수다(되돌리기 가능). 이걸 빼면
        // 보드가 비어 있을 때 승리 대신 패배로 오판한다.
        for f in foundationIDs {
            guard let top = topCard(f) else { continue }
            if tableauIDs.contains(where: { canDrop([top], from: f, to: $0) }) { return true }
            if cellIDs.contains(where: { canDrop([top], from: f, to: $0) }) { return true }
        }
        return false
    }

    public override func refreshStatus() {
        if foundationIDs.allSatisfy({ pile($0).count == 13 }) {
            status = .won
            return
        }
        guard status == .playing else { return }
        if !hasAnyMove() { status = .lost }
    }
}
