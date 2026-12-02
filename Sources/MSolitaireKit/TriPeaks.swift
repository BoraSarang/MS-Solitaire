// TriPeaks.swift — 트라이픽스: 3봉우리 28장, 스톡 1패스, K-A 연결, 연속 점수.

import Foundation

public final class TriPeaks: BaseGame {
    public static let slotCount = 28
    public static let rowCounts = [3, 6, 9, 10]
    public static let rowStarts = [0, 3, 9, 18]
    public static let rowXs: [[CGFloat]] = [
        [1.5, 4.5, 7.5],
        [1.0, 2.0, 4.0, 5.0, 7.0, 8.0],
        [0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5],
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
    ]

    public init(seed: UInt64, options: GameOptions) {
        var piles: [Pile] = []
        piles.append(Pile(PileID(.stock, 0)))
        piles.append(Pile(PileID(.waste, 0)))
        for i in 0..<Self.slotCount { piles.append(Pile(PileID(.peak, i))) }
        super.init(kind: .triPeaks, piles: piles, options: options, seed: seed)
        deal()
    }

    private func deal() {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        for i in 0..<Self.slotCount {
            var card = deck[i]
            card.isFaceUp = Self.row(of: i) == 3
            piles[2 + i].cards = [card]
        }
        var wasteCard = deck[Self.slotCount]
        wasteCard.isFaceUp = true
        setCards(PileID(.waste, 0), [wasteCard])
        var stock = Array(deck[(Self.slotCount + 1)...])
        for i in stock.indices { stock[i].isFaceUp = false }
        setCards(PileID(.stock, 0), stock)
        score = 0
        moves = 0
        streak = 0
        passes = 0
        status = .playing
    }

    private var stockID: PileID { PileID(.stock, 0) }
    private var wasteID: PileID { PileID(.waste, 0) }
    public var slotIDs: [PileID] { (0..<Self.slotCount).map { PileID(.peak, $0) } }

    // MARK: 좌표·커버

    public static func row(of index: Int) -> Int {
        if index < 3 { return 0 }
        if index < 9 { return 1 }
        if index < 18 { return 2 }
        return 3
    }

    public static func x(of index: Int) -> CGFloat {
        let row = row(of: index)
        return rowXs[row][index - rowStarts[row]]
    }

    public static func children(of index: Int) -> [Int] {
        let row = row(of: index)
        guard row < 3 else { return [] }
        let cx = x(of: index)
        let nextStart = rowStarts[row + 1]
        let nextCount = rowCounts[row + 1]
        var result: [Int] = []
        for i in 0..<nextCount where abs(rowXs[row + 1][i] - cx) == 0.5 {
            result.append(nextStart + i)
        }
        return result
    }

    public func isUncovered(_ id: PileID) -> Bool {
        guard id.kind == .peak, topCard(id) != nil else { return false }
        return Self.children(of: id.index).allSatisfy { isEmpty(PileID(.peak, $0)) }
    }

    public func isAvailable(_ id: PileID) -> Bool {
        guard let card = topCard(id), card.isFaceUp else { return false }
        return isUncovered(id)
    }

    public func availableSlots() -> [Int] {
        (0..<Self.slotCount).filter {
            isAvailable(PileID(.peak, $0))
        }
    }

    // MARK: 스톡

    public override func drawFromStock() {
        guard status == .playing, !isEmpty(stockID) else { return }
        lastMove = nil
        let stock = pile(stockID)
        var card = stock[stock.count - 1]
        card.isFaceUp = true
        setCards(stockID, Array(stock.dropLast()))
        addCards([card], to: wasteID)
        streak = 0
        registerMove()
        updateStatus()
    }

    // MARK: 카드 제거

    public func canPlay(slot index: Int) -> Bool {
        guard let top = topCard(wasteID), isAvailable(PileID(.peak, index)),
              let card = topCard(PileID(.peak, index)) else { return false }
        return Self.adjacent(card.rank, top.rank)
    }

    public static func adjacent(_ a: Rank, _ b: Rank) -> Bool {
        let diff = abs(a.rawValue - b.rawValue)
        let circular = 13 - diff
        return diff == 1 || circular == 1
    }

    @discardableResult
    public func play(slot index: Int) -> Bool {
        guard status == .playing, canPlay(slot: index) else { return false }
        lastMove = nil
        let id = PileID(.peak, index)
        let wasTip = Self.row(of: index) == 0
        let clearedTips = (0..<3).filter { isEmpty(PileID(.peak, $0)) }.count
        let card = removeCards(id, startingAt: 0, count: 1)
        addCards(card, to: wasteID)
        streak += 1
        score += streak
        if wasTip {
            score += (clearedTips < 2) ? 15 : 30
        }
        flipUncovered()
        registerMove()
        updateStatus()
        return true
    }

    private func flipUncovered() {
        for id in slotIDs where !isEmpty(id) {
            if topCard(id)?.isFaceUp == false, isUncovered(id) {
                setFaceUp(id, at: 0, true)
            }
        }
    }

    func updateStatus() {
        if slotIDs.allSatisfy({ isEmpty($0) }) {
            score += 50
            status = .won
            return
        }
        if isEmpty(stockID) && !hasAnyPlay() {
            status = .lost
        }
    }

    public func hasAnyPlay() -> Bool {
        availableSlots().contains { canPlay(slot: $0) }
    }

    // MARK: 힌트

    public override func hint() -> Hint? {
        let plays = availableSlots().filter { canPlay(slot: $0) }
        guard !plays.isEmpty else {
            if !isEmpty(stockID) {
                return Hint(action: .stock, from: stockID)
            }
            return Hint(action: .none)
        }

        // 1수 앞을 내다본다: 이 수를 둔 뒤 확정 패배면 후보에서 뺀다.
        let saved = snapshot()
        let savedLast = lastMove
        var candidates: [HintCandidate] = []

        for index in plays {
            let reveals = revealCount(index)
            _ = play(slot: index)
            let outcome = status
            let nextHasPlay = hasAnyPlay()
            let nextStreak = streak
            restore(saved)
            lastMove = savedLast

            if outcome == .lost { continue }
            var score = reveals * 100
            if outcome == .won {
                score += 100_000
            } else {
                score += nextHasPlay ? 1_000 : 100
                score += nextStreak * 10
            }
            candidates.append(HintCandidate(
                hint: Hint(action: .move, from: PileID(.peak, index),
                           to: PileID(.peak, index), cardIndex: 0),
                score: score, cardID: nil))
        }

        if let best = bestCandidate(candidates) { return best.hint }
        // 모든 수가 패배로 이어진다면 스톡밖에 답이 없다.
        if !isEmpty(stockID) {
            return Hint(action: .stock, from: stockID)
        }
        return Hint(action: .none)
    }

    private func revealCount(_ index: Int) -> Int {
        // 이 카드가 사라졌을 때 새로 드러나는 카드 수(부모 방향).
        let row = Self.row(of: index)
        guard row > 0 else { return 2 }
        let cx = Self.x(of: index)
        let prevStart = Self.rowStarts[row - 1]
        let prevCount = Self.rowCounts[row - 1]
        var count = 0
        for i in 0..<prevCount where abs(Self.rowXs[row - 1][i] - cx) == 0.5 {
            let parent = prevStart + i
            if Self.children(of: parent).allSatisfy({ $0 == index || isEmpty(PileID(.peak, $0)) }) {
                count += 1
            }
        }
        return count
    }

    public override func isSelectable(_ pile: PileID, at index: Int) -> Bool {
        isAvailable(pile)
    }
}
