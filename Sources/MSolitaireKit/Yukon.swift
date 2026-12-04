// Yukon.swift — 유콘: 앞면 카드와 그 위 카드를 색 교대·인접 랭크로 옮긴다.

import Foundation

public final class Yukon: BaseGame {
    public static let columns = 7

    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        for i in 0..<4 { piles.append(Pile(PileID(.foundation, i))) }
        for i in 0..<Self.columns { piles.append(Pile(PileID(.tableau, i))) }
        super.init(kind: .yukon, piles: piles, options: options, seed: seed)
        deal()
    }

    private var foundationIDs: [PileID] { (0..<4).map { PileID(.foundation, $0) } }
    private var tableauIDs: [PileID] { (0..<Self.columns).map { PileID(.tableau, $0) } }

    private func deal() {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        var index = 0
        for column in 0..<Self.columns {
            var cards: [Card] = []
            if column == 0 {
                // 1열은 앞면 1장만 깐다.
                var card = deck[index]
                index += 1
                card.isFaceUp = true
                cards.append(card)
            } else {
                for _ in 0..<column {
                    var card = deck[index]
                    index += 1
                    card.isFaceUp = false
                    cards.append(card)
                }
                for _ in 0..<5 {
                    var card = deck[index]
                    index += 1
                    card.isFaceUp = true
                    cards.append(card)
                }
            }
            setCards(PileID(.tableau, column), cards)
        }
        score = 0
        moves = 0
        passes = 0
        status = .playing
    }

    // MARK: 이동

    public override func movableRun(from id: PileID, at index: Int) -> [Card]? {
        let cards = pile(id)
        guard cards.indices.contains(index), cards[index].isFaceUp else { return nil }
        switch id.kind {
        case .tableau:
            // 유콘은 순서와 무관하게 앞면 카드와 그 위 전부를 집을 수 있다.
            return Array(cards[index...])
        case .foundation:
            return index == cards.count - 1 ? [cards[index]] : nil
        default:
            return nil
        }
    }

    public override func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool {
        guard let first = cards.first else { return false }
        switch to.kind {
        case .foundation:
            guard cards.count == 1 else { return false }
            if let top = topCard(to) {
                return top.suit == first.suit && first.rank.rawValue == top.rank.rawValue + 1
            }
            return first.rank == .ace
        case .tableau:
            if let top = topCard(to) {
                return top.rank.rawValue == first.rank.rawValue + 1
                    && top.suit.isRed != first.suit.isRed
            }
            return true
        default:
            return false
        }
    }

    public override func performMove(from: PileID, at index: Int, to: PileID) -> Bool {
        guard status == .playing,
              let run = movableRun(from: from, at: index),
              canDrop(run, from: from, to: to) else { return false }
        recordMove(from: from, at: index, count: run.count, to: to)
        let removed = removeCards(from, startingAt: index, count: run.count)
        addCards(removed, to: to)

        var delta = to.kind == .foundation ? 10 : 0
        if from.kind == .tableau, topCard(from)?.isFaceUp == false {
            flipTop(from)
            delta += 5
        }
        registerMove(score: delta)
        refreshStatus()
        return true
    }

    public override func autoMoveTarget(from: PileID, at index: Int) -> PileID? {
        guard let run = movableRun(from: from, at: index), run.count == 1 else { return nil }
        for id in foundationIDs where canDrop(run, from: from, to: id) { return id }
        return nil
    }

    public override func hint() -> Hint? {
        for from in tableauIDs {
            let cards = pile(from)
            for index in cards.indices where cards[index].isFaceUp {
                guard let run = movableRun(from: from, at: index) else { continue }
                for to in foundationIDs where canDrop(run, from: from, to: to) {
                    return Hint(action: .move, from: from, to: to, cardIndex: index)
                }
                for to in tableauIDs where to != from && canDrop(run, from: from, to: to) {
                    // 빈 열로 통째로 옮기는 것은 진전이 아니다.
                    if isEmpty(to), index == 0 { continue }
                    return Hint(action: .move, from: from, to: to, cardIndex: index)
                }
            }
        }
        return Hint(action: .none)
    }

    // MARK: 상태

    public override func refreshStatus() {
        status = foundationIDs.allSatisfy { count($0) == 13 } ? .won : .playing
    }
}
