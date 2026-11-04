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
        // 1) 파운데이션
        for t in tableauIDs {
            guard let top = topCard(t),
                  let f = foundationIDs.first(where: { canDrop([top], from: t, to: $0) }) else { continue }
            return Hint(action: .move, from: t, to: f, cardIndex: pile(t).count - 1)
        }
        for c in cellIDs {
            guard let top = topCard(c),
                  let f = foundationIDs.first(where: { canDrop([top], from: c, to: $0) }) else { continue }
            return Hint(action: .move, from: c, to: f, cardIndex: pile(c).count - 1)
        }
        // 2) 빈 열을 만드는 수
        for t in tableauIDs where !isEmpty(t) {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                if let dest = tableauIDs.first(where: { $0 != t && isEmpty($0) && canDrop(run, from: t, to: $0) }) {
                    return Hint(action: .move, from: t, to: dest, cardIndex: i)
                }
                if i == cards.count - 1 { break }
            }
        }
        // 3) 다른 열로 옮겨 카드를 정리하는 수
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t && !isEmpty(dest) && canDrop(run, from: t, to: dest) {
                    return Hint(action: .move, from: t, to: dest, cardIndex: i)
                }
                if i == cards.count - 1 { break }
            }
        }
        // 4) 프리셀로 옮겨 열기
        for t in tableauIDs where !isEmpty(t) {
            let cards = pile(t)
            guard let last = cards.indices.last else { continue }
            for c in cellIDs where canDrop([cards[last]], from: t, to: c) {
                return Hint(action: .move, from: t, to: c, cardIndex: last)
            }
        }
        return Hint(action: .none)
    }

    public override func refreshStatus() {
        if foundationIDs.allSatisfy({ pile($0).count == 13 }) {
            status = .won
        }
    }
}
