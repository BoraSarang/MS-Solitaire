// Spider.swift — 스파이더: 1·2·4무늬, 10열, 스톡 5회, 같은 무늬 K→A 세트.

import Foundation

public final class Spider: BaseGame {
    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        for i in 0..<8 { piles.append(Pile(PileID(.foundation, i))) }
        piles.append(Pile(PileID(.stock, 0)))
        for i in 0..<10 { piles.append(Pile(PileID(.tableau, i))) }
        super.init(kind: .spider, piles: piles, options: options, seed: seed)
        deal()
    }

    private func deal() {
        let deck = Deck.shuffled(Deck.spider(suits: options.spiderSuits), seed: seed)
        var index = 0
        for column in 0..<10 {
            let count = column < 4 ? 6 : 5
            for row in 0..<count {
                var card = deck[index]
                index += 1
                card.isFaceUp = (row == count - 1)
                piles[9 + column].cards.append(card)
            }
        }
        var stock = Array(deck[index...])
        for i in stock.indices { stock[i].isFaceUp = false }
        setCards(PileID(.stock, 0), stock)
        score = 500
        moves = 0
        status = .playing
    }

    public var tableauIDs: [PileID] { (0..<10).map { PileID(.tableau, $0) } }
    public var stockID: PileID { PileID(.stock, 0) }
    public var foundationIDs: [PileID] { (0..<8).map { PileID(.foundation, $0) } }

    public var canDealStock: Bool {
        !isEmpty(stockID) && tableauIDs.allSatisfy { !isEmpty($0) }
    }

    public override func drawFromStock() {
        guard status == .playing, canDealStock else { return }
        let stock = pile(stockID)
        var drawn = Array(stock.suffix(10))
        for i in drawn.indices { drawn[i].isFaceUp = true }
        var remaining = stock
        remaining.removeLast(10)
        setCards(stockID, remaining)
        for (i, card) in drawn.enumerated() {
            addCards([card], to: PileID(.tableau, i))
        }
        registerMove(score: -1)
        checkSets()
    }

    // MARK: 선택·이동

    public override func movableRun(from id: PileID, at index: Int) -> [Card]? {
        guard id.kind == .tableau else { return nil }
        let cards = pile(id)
        guard cards.indices.contains(index), cards[index].isFaceUp else { return nil }
        var run: [Card] = [cards[index]]
        var i = index + 1
        while i < cards.count {
            let prev = run[run.count - 1]
            let next = cards[i]
            guard next.isFaceUp,
                  next.suit == prev.suit,
                  next.rank.rawValue == prev.rank.rawValue - 1 else { return nil }
            run.append(next)
            i += 1
        }
        return run
    }

    public override func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool {
        guard let first = cards.first, !cards.isEmpty, to.kind == .tableau, from != to else {
            return false
        }
        guard let top = topCard(to) else { return true }
        return top.isFaceUp && first.rank.rawValue == top.rank.rawValue - 1
    }

    @discardableResult
    public override func performMove(from: PileID, at index: Int, to: PileID) -> Bool {
        guard status == .playing,
              let run = movableRun(from: from, at: index),
              canDrop(run, from: from, to: to) else { return false }
        let removed = removeCards(from, startingAt: index, count: run.count)
        addCards(removed, to: to)
        if from.kind == .tableau, topCard(from)?.isFaceUp == false { flipTop(from) }
        registerMove(score: -1)
        checkSets()
        return true
    }

    /// 열 끝의 같은 무늬 K→A 13장을 파운데이션으로 옮긴다.
    func checkSets() {
        var found = true
        while found {
            found = false
            for t in tableauIDs {
                let cards = pile(t)
                guard cards.count >= 13 else { continue }
                let suffix = Array(cards.suffix(13))
                guard suffix.first?.rank == .king, suffix.last?.rank == .ace else { continue }
                guard let suit = suffix.first?.suit, suffix.allSatisfy({ $0.suit == suit }) else { continue }
                guard suffix.enumerated().allSatisfy({ $0.element.rank.rawValue == 13 - $0.offset }) else { continue }
                _ = removeCards(t, startingAt: cards.count - 13, count: 13)
                if let slot = foundationIDs.first(where: { isEmpty($0) }) {
                    addCards(suffix, to: slot)
                }
                // 세트를 걷어낸 뒤 드러난 카드는 앞면으로 뒤집는다.
                flipTop(t)
                score += 100
                found = true
                if foundationIDs.allSatisfy({ !isEmpty($0) }) {
                    status = .won
                }
                break
            }
        }
    }

    public override func autoMoveTarget(from: PileID, at index: Int) -> PileID? {
        guard let run = movableRun(from: from, at: index), run.count == 1, let card = run.first else {
            return nil
        }
        for t in tableauIDs where t != from {
            guard let top = topCard(t), top.rank.rawValue == card.rank.rawValue + 1 else { continue }
            if top.suit == card.suit { return t }
        }
        for t in tableauIDs where t != from {
            guard let top = topCard(t), top.rank.rawValue == card.rank.rawValue + 1 else { continue }
            return t
        }
        if let empty = tableauIDs.first(where: { $0 != from && isEmpty($0) }) { return empty }
        return nil
    }

    // MARK: 힌트

    public override func hint() -> Hint? {
        // 1) 세트 완성 직전
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t {
                    guard let top = topCard(dest),
                          top.rank.rawValue == cards[i].rank.rawValue + 1,
                          top.suit == cards[i].suit,
                          canDrop(run, from: t, to: dest) else { continue }
                    return Hint(action: .move, from: t, to: dest, cardIndex: i)
                }
                if i == cards.count - 1 { break }
            }
        }
        // 2) 같은 무늬 이어 붙이기
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t {
                    guard let top = topCard(dest),
                          top.rank.rawValue == cards[i].rank.rawValue + 1,
                          top.suit == cards[i].suit,
                          canDrop(run, from: t, to: dest) else { continue }
                    return Hint(action: .move, from: t, to: dest, cardIndex: i)
                }
                if i == cards.count - 1 { break }
            }
        }
        // 3) 빈 열로
        for t in tableauIDs where !isEmpty(t) {
            let cards = pile(t)
            if let i = cards.indices.last, cards[i].isFaceUp,
               let dest = tableauIDs.first(where: { $0 != t && isEmpty($0) }) {
                return Hint(action: .move, from: t, to: dest, cardIndex: i)
            }
        }
        // 4) 스톡
        if canDealStock {
            return Hint(action: .stock, from: stockID)
        }
        return Hint(action: .none)
    }
}
