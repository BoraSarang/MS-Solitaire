// Pyramid.swift — 피라미드: 합 13 짝, King 단독, 스톡 3패스.

import Foundation

public final class Pyramid: BaseGame {
    public static let slotCount = 28

    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        piles.append(Pile(PileID(.stock, 0)))
        piles.append(Pile(PileID(.waste, 0)))
        for i in 0..<Self.slotCount { piles.append(Pile(PileID(.pyramid, i))) }
        super.init(kind: .pyramid, piles: piles, options: options, seed: seed)
        deal()
    }

    private func deal() {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        for i in 0..<Self.slotCount {
            piles[2 + i].cards = [deck[i]]
        }
        var stock = Array(deck[Self.slotCount...])
        for i in stock.indices { stock[i].isFaceUp = false }
        setCards(PileID(.stock, 0), stock)
        score = 0
        moves = 0
        passes = 0
        status = .playing
    }

    private var stockID: PileID { PileID(.stock, 0) }
    private var wasteID: PileID { PileID(.waste, 0) }
    public var slotIDs: [PileID] { (0..<Self.slotCount).map { PileID(.pyramid, $0) } }

    // MARK: 피라미드 좌표

    /// 행 r의 첫 슬롯 번호: r(r+1)/2.
    public static func rowStart(_ row: Int) -> Int { row * (row + 1) / 2 }
    public static func row(of index: Int) -> Int {
        var row = 0
        while rowStart(row + 1) <= index { row += 1 }
        return row
    }
    public static func children(of index: Int) -> [Int] {
        let row = row(of: index)
        guard row < 6 else { return [] }
        let p = index - rowStart(row)
        let next = rowStart(row + 1)
        return [next + p, next + p + 1]
    }
    public static func parents(of index: Int) -> [Int] {
        let row = row(of: index)
        guard row > 0 else { return [] }
        let p = index - rowStart(row)
        var result: [Int] = []
        if p - 1 >= 0 { result.append(rowStart(row - 1) + p - 1) }
        if p < row { result.append(rowStart(row - 1) + p) }
        return result
    }

    public func isAvailable(_ id: PileID) -> Bool {
        guard let card = topCard(id) else { return false }
        if id.kind == .waste { return true && card.isFaceUp }
        guard id.kind == .pyramid else { return false }
        return Self.children(of: id.index).allSatisfy { isEmpty(PileID(.pyramid, $0)) }
    }

    public func availableCards() -> [(PileID, Card)] {
        var result: [(PileID, Card)] = []
        for id in slotIDs {
            if isAvailable(id), let card = topCard(id) { result.append((id, card)) }
        }
        if let top = topCard(wasteID) { result.append((wasteID, top)) }
        return result
    }

    // MARK: 스톡

    public override func drawFromStock() {
        guard status == .playing else { return }
        if !isEmpty(stockID) {
            let stock = pile(stockID)
            var card = stock[stock.count - 1]
            card.isFaceUp = true
            setCards(stockID, Array(stock.dropLast()))
            addCards([card], to: wasteID)
            moves += 1
            started = true
            updateStatus()
            return
        }
        guard !isEmpty(wasteID), passes < 2 else {
            updateStatus()
            return
        }
        let recycled = pile(wasteID).reversed().map { card -> Card in
            var c = card
            c.isFaceUp = false
            return c
        }
        setCards(stockID, recycled)
        setCards(wasteID, [])
        passes += 1
        moves += 1
        started = true
    }

    // MARK: 짝 제거

    public func canPair(_ a: PileID, _ b: PileID) -> Bool {
        guard a != b,
              isAvailable(a), isAvailable(b),
              let ca = topCard(a), let cb = topCard(b) else { return false }
        return ca.rank.value13 + cb.rank.value13 == 13
    }

    @discardableResult
    public func removePair(_ a: PileID, _ b: PileID?) -> Bool {
        guard status == .playing else { return false }
        var removedRows: Set<Int> = []
        if let b {
            guard canPair(a, b) else { return false }
            _ = removeCards(a, startingAt: count(a) - 1, count: 1)
            _ = removeCards(b, startingAt: count(b) - 1, count: 1)
            if a.kind == .pyramid { removedRows.insert(Self.row(of: a.index)) }
            if b.kind == .pyramid { removedRows.insert(Self.row(of: b.index)) }
        } else {
            guard isAvailable(a), let card = topCard(a), card.rank == .king else { return false }
            _ = removeCards(a, startingAt: count(a) - 1, count: 1)
            if a.kind == .pyramid { removedRows.insert(Self.row(of: a.index)) }
        }
        score += 5
        awardRows(removedRows)
        registerMove()
        updateStatus()
        return true
    }

    private func awardRows(_ rows: Set<Int>) {
        let bonuses = [25, 50, 75, 100, 150, 250, 500]
        for row in rows {
            let start = Self.rowStart(row)
            let end = start + row
            let empty = (start...end).allSatisfy { isEmpty(PileID(.pyramid, $0)) }
            guard empty else { continue }
            score += bonuses[min(6 - row, bonuses.count - 1)]
        }
    }

    public func hasAnyPair() -> Bool {
        let cards = availableCards()
        for i in cards.indices {
            if cards[i].1.rank == .king { return true }
            for j in (i + 1)..<cards.count where cards[i].1.rank.value13 + cards[j].1.rank.value13 == 13 {
                return true
            }
        }
        return false
    }

    func updateStatus() {
        if slotIDs.allSatisfy({ isEmpty($0) }) {
            status = .won
            return
        }
        if isEmpty(stockID) && passes >= 2 && !hasAnyPair() {
            status = .lost
        }
    }

    // MARK: 힌트

    public override func hint() -> Hint? {
        let cards = availableCards()
        // 1) King
        if let king = cards.first(where: { $0.1.rank == .king }) {
            return Hint(action: .move, from: king.0, to: king.0, cardIndex: 0)
        }
        // 2) 합 13 짝 (웨이스트를 쓰지 않는 짝 우선)
        for i in cards.indices {
            for j in (i + 1)..<cards.count where cards[i].1.rank.value13 + cards[j].1.rank.value13 == 13 {
                let usesWaste = cards[i].0.kind == .waste || cards[j].0.kind == .waste
                if !usesWaste {
                    return Hint(action: .move, from: cards[i].0, to: cards[j].0, cardIndex: 0)
                }
            }
        }
        for i in cards.indices {
            for j in (i + 1)..<cards.count where cards[i].1.rank.value13 + cards[j].1.rank.value13 == 13 {
                return Hint(action: .move, from: cards[i].0, to: cards[j].0, cardIndex: 0)
            }
        }
        // 3) 스톡
        if !isEmpty(stockID) || (!isEmpty(wasteID) && passes < 2) {
            return Hint(action: .stock, from: stockID)
        }
        return Hint(action: .none)
    }

    public override func isSelectable(_ pile: PileID, at index: Int) -> Bool {
        isAvailable(pile)
    }
}
