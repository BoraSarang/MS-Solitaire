// Golf.swift — 골프: 7열 5장을 웨이스트에 인접 랭크로 걷어낸다.

import Foundation

public final class Golf: BaseGame {
    public static let columns = 7
    public static let columnHeight = 5

    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        piles.append(Pile(PileID(.stock, 0)))
        piles.append(Pile(PileID(.waste, 0)))
        for i in 0..<Self.columns { piles.append(Pile(PileID(.tableau, i))) }
        super.init(kind: .golf, piles: piles, options: options, seed: seed)
        deal()
    }

    private var tableauIDs: [PileID] { (0..<Self.columns).map { PileID(.tableau, $0) } }

    private func deal() {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        var index = 0
        for column in 0..<Self.columns {
            var cards: [Card] = []
            for _ in 0..<Self.columnHeight {
                var card = deck[index]
                index += 1
                card.isFaceUp = true
                cards.append(card)
            }
            setCards(PileID(.tableau, column), cards)
        }
        // 클래식 골프처럼 한 장을 뒤집어 웨이스트를 시작한다.
        var starter = deck[index]
        index += 1
        starter.isFaceUp = true
        setCards(PileID(.waste, 0), [starter])
        var stock = Array(deck[index...])
        for i in stock.indices { stock[i].isFaceUp = false }
        setCards(PileID(.stock, 0), stock)
        score = 0
        moves = 0
        passes = 0
        status = .playing
    }

    // MARK: 스톡

    public override func drawFromStock() {
        let stock = pile(PileID(.stock, 0))
        guard let card = stock.last else { return }
        var drawn = card
        drawn.isFaceUp = true
        setCards(PileID(.stock, 0), Array(stock.dropLast()))
        addCards([drawn], to: PileID(.waste, 0))
        moves += 1
        started = true
        refreshStatus()
    }

    // MARK: 이동

    public override func movableRun(from id: PileID, at index: Int) -> [Card]? {
        guard id.kind == .tableau else { return nil }
        let cards = pile(id)
        guard index == cards.count - 1, let card = cards.last, card.isFaceUp else { return nil }
        return [card]
    }

    public override func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool {
        guard cards.count == 1, let card = cards.first else { return false }
        guard to.kind == .waste, from.kind == .tableau else { return false }
        guard let top = topCard(to) else { return false }
        // A와 K는 이어지지 않는다(클래식 골프).
        return abs(card.rank.rawValue - top.rank.rawValue) == 1
    }

    public override func performMove(from: PileID, at index: Int, to: PileID) -> Bool {
        guard status == .playing,
              let run = movableRun(from: from, at: index),
              canDrop(run, from: from, to: to) else { return false }
        recordMove(from: from, at: index, count: run.count, to: to)
        let removed = removeCards(from, startingAt: index, count: run.count)
        addCards(removed, to: to)
        registerMove(score: 5)
        refreshStatus()
        return true
    }

    public override func autoMoveTarget(from id: PileID, at index: Int) -> PileID? {
        let waste = PileID(.waste, 0)
        guard let run = movableRun(from: id, at: index),
              canDrop(run, from: id, to: waste) else { return nil }
        return waste
    }

    public override func hint() -> Hint? {
        let waste = PileID(.waste, 0)
        guard let top = topCard(waste) else { return Hint(action: .none) }
        for id in tableauIDs {
            guard let card = topCard(id) else { continue }
            if abs(card.rank.rawValue - top.rank.rawValue) == 1 {
                return Hint(action: .move, from: id, to: waste,
                            cardIndex: pile(id).count - 1)
            }
        }
        if !isEmpty(PileID(.stock, 0)) {
            return Hint(action: .stock, from: PileID(.stock, 0))
        }
        return Hint(action: .none)
    }

    // MARK: 상태

    public override func refreshStatus() {
        if tableauIDs.allSatisfy({ isEmpty($0) }) {
            if status != .won {
                score += 100
                status = .won
            }
            return
        }
        if isEmpty(PileID(.stock, 0)), !hasPlay() {
            status = .lost
        } else if status != .won {
            status = .playing
        }
    }

    private func hasPlay() -> Bool {
        guard let top = topCard(PileID(.waste, 0)) else { return false }
        return tableauIDs.contains { id in
            guard let card = topCard(id) else { return false }
            return abs(card.rank.rawValue - top.rank.rawValue) == 1
        }
    }
}
