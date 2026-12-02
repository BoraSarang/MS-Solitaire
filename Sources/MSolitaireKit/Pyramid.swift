// Pyramid.swift — 피라미드: 합 13 짝, King 단독, 스톡 3패스.
// Microsoft Solitaire Collection과 같이 스톡 맨 위 카드는 앞면으로 보이며,
// 스톡 맨 위·웨이스트 맨 위·드러난 피라미드 카드를 서로 짝지을 수 있다.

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
        // MS Solitaire Collection은 스톡을 앞면으로 둔다(맨 위만 보인다).
        for i in stock.indices { stock[i].isFaceUp = true }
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
        // 스톡·웨이스트 맨 위는 앞면일 때 사용할 수 있다.
        if id.kind == .stock || id.kind == .waste { return card.isFaceUp }
        guard id.kind == .pyramid else { return false }
        return Self.children(of: id.index).allSatisfy { isEmpty(PileID(.pyramid, $0)) }
    }

    public func availableCards() -> [(PileID, Card)] {
        var result: [(PileID, Card)] = []
        for id in slotIDs {
            if isAvailable(id), let card = topCard(id) { result.append((id, card)) }
        }
        if let top = topCard(wasteID), top.isFaceUp { result.append((wasteID, top)) }
        if let top = topCard(stockID), top.isFaceUp { result.append((stockID, top)) }
        return result
    }

    // MARK: 스톡

    public override func drawFromStock() {
        guard status == .playing else { return }
        lastMove = nil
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
            c.isFaceUp = true
            return c
        }
        setCards(stockID, recycled)
        setCards(wasteID, [])
        passes += 1
        moves += 1
        started = true
        updateStatus()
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
        lastMove = nil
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
        // 스톡이 비었고 짝이 없을 때: 3패스를 다 썼거나, 재순환할 웨이스트조차 없으면 패배.
        if isEmpty(stockID) && !hasAnyPair() && (passes >= 2 || isEmpty(wasteID)) {
            status = .lost
        }
    }

    // MARK: 힌트

    public override func hint() -> Hint? {
        let cards = availableCards()
        guard !cards.isEmpty else {
            if !isEmpty(stockID) || (!isEmpty(wasteID) && passes < 2) {
                return Hint(action: .stock, from: stockID)
            }
            return Hint(action: .none)
        }

        // 1수 앞을 내다본다: 짝을 지운 뒤 확정 패배면 후보에서 뺀다.
        let saved = snapshot()
        var candidates: [HintCandidate] = []

        func consider(_ a: PileID, _ b: PileID?) {
            let before = availableCards().filter { $0.0.kind == .pyramid }.count
            let removed = [a, b].compactMap { $0 }
            let removedPyramid = removed.filter { $0.kind == .pyramid }.count
            let usesSide = removed.contains { $0.kind == .waste || $0.kind == .stock }

            _ = removePair(a, b)
            let outcome = status
            let after = availableCards().filter { $0.0.kind == .pyramid }.count
            restore(saved)

            if outcome == .lost { return }
            // 새로 드러난 피라미드 카드를 가장 높게, 그다음 제거한 카드 수를 본다.
            let revealed = max(0, after - (before - removedPyramid))
            var score = revealed * 100 + removedPyramid * 10
            if usesSide { score -= 5 }
            if outcome == .won { score += 100_000 }
            candidates.append(HintCandidate(
                hint: Hint(action: .move, from: a, to: b ?? a, cardIndex: 0),
                score: score, cardID: nil))
        }

        // King 단독
        for (id, card) in cards where card.rank == .king {
            consider(id, nil)
        }
        // 합 13 짝
        for i in cards.indices {
            for j in (i + 1)..<cards.count
            where cards[i].1.rank.value13 + cards[j].1.rank.value13 == 13 {
                consider(cards[i].0, cards[j].0)
            }
        }

        if let best = bestCandidate(candidates) { return best.hint }
        // 모든 짝이 패배로 이어진다면 스톡·재순환밖에 답이 없다.
        if !isEmpty(stockID) || (!isEmpty(wasteID) && passes < 2) {
            return Hint(action: .stock, from: stockID)
        }
        return Hint(action: .none)
    }

    public override func isSelectable(_ pile: PileID, at index: Int) -> Bool {
        isAvailable(pile)
    }

    /// v0.4.1 이전 저장 파일은 스톡이 뒷면이므로 앞면으로 올려 복원한다.
    public override func restore(_ snapshot: GameSnapshot) {
        super.restore(snapshot)
        guard snapshot.kind == .pyramid else { return }
        let stock = pile(stockID).map { card -> Card in
            var c = card
            c.isFaceUp = true
            return c
        }
        setCards(stockID, stock)
        let waste = pile(wasteID).map { card -> Card in
            var c = card
            c.isFaceUp = true
            return c
        }
        setCards(wasteID, waste)
    }
}
