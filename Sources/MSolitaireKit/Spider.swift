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

    /// 스톡이 남았는데 탁자 카드가 10장 미만이면 빈 열을 영구히 채울 수 없어
    /// 스톡을 다시 배분할 수 없다. 카드는 만들 수 없으므로 이 판은 끝이다.
    public var isStockLockedForever: Bool {
        !isEmpty(stockID)
            && tableauIDs.reduce(0) { $0 + pile($1).count } < tableauIDs.count
    }

    public override func drawFromStock() {
        guard status == .playing, canDealStock else { return }
        lastMove = nil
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
        refreshStatus()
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
        recordMove(from: from, at: index, count: run.count, to: to)
        let removed = removeCards(from, startingAt: index, count: run.count)
        addCards(removed, to: to)
        if from.kind == .tableau, topCard(from)?.isFaceUp == false { flipTop(from) }
        registerMove(score: -1)
        checkSets()
        refreshStatus()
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
        // 스톡이 잠겼더라도 탁자 이동은 계속 가능하므로 힌트를 제공한다.
        var candidates: [HintCandidate] = []

        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t && canDrop(run, from: t, to: dest) {
                    // 열 전체를 빈 열로: 빈 열만 자리를 바꾸는 무진전 수.
                    if i == 0 && isEmpty(dest) { continue }
                    var score = 0
                    let sameSuit = topCard(dest)?.suit == cards[i].suit
                    if sameSuit {
                        // 같은 무늬 K→A 런에 이어 붙이는 수가 가장 좋다.
                        score += 800 + min(run.count, 13) * 10
                    } else if !isEmpty(dest) {
                        score += 200
                    }
                    if i > 0 && !cards[i - 1].isFaceUp { score += 400 }
                    if isEmpty(dest) { score += 100 }
                    candidates.append(HintCandidate(
                        hint: Hint(action: .move, from: t, to: dest, cardIndex: i),
                        score: score, cardID: cards[i].id))
                }
                if i == cards.count - 1 { break }
            }
        }

        if let best = bestCandidate(candidates) { return best.hint }
        if canDealStock { return Hint(action: .stock, from: stockID) }
        return Hint(action: .none)
    }

    /// 스톡을 더 딜할 수 없고, 빈 열끼리 자리만 바꾸는 수밖에 없으면 교착.
    private func hasAnyMove() -> Bool {
        if canDealStock { return true }
        for t in tableauIDs {
            let cards = pile(t)
            for i in cards.indices where cards[i].isFaceUp {
                guard let run = movableRun(from: t, at: i) else { continue }
                for dest in tableauIDs where dest != t && canDrop(run, from: t, to: dest) {
                    if i == 0 && isEmpty(dest) { continue }
                    return true
                }
                if i == cards.count - 1 { break }
            }
        }
        return false
    }

    public override func refreshStatus() {
        guard status == .playing else { return }
        // 스톡이 영구히 잠겼더라도 탁자에 둘 수 있는 수가 남아 있으면 계속 둘 수 있게 한다.
        // 패배는 실제로 아무 수도 없을 때만 확정해, 되살릴 수 있는 판을 뺏지 않는다.
        if !hasAnyMove() { status = .lost }
    }
}
