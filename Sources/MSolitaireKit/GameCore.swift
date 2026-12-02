// GameCore.swift — 모든 게임이 공유하는 더미·스냅숏·힌트 모델.

import Foundation

public enum PileKind: String, Codable, Sendable, CaseIterable {
    case stock
    case waste
    case foundation
    case tableau
    case freeCell
    case pyramid
    case peak
}

public struct PileID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let kind: PileKind
    public let index: Int

    public init(_ kind: PileKind, _ index: Int = 0) {
        self.kind = kind
        self.index = index
    }

    public var description: String { "\(kind.rawValue):\(index)" }
}

public struct Pile: Identifiable, Codable, Sendable, Equatable {
    public let id: PileID
    public var cards: [Card]

    public init(_ id: PileID, _ cards: [Card] = []) {
        self.id = id
        self.cards = cards
    }
}

public enum GameStatus: String, Codable, Sendable {
    case playing
    case won
    case lost
}

public enum HintAction: String, Sendable {
    case move
    case stock
    case none
}

public struct Hint: Equatable, Sendable {
    public var action: HintAction
    public var from: PileID?
    public var to: PileID?
    public var cardIndex: Int?
    /// 화면에서 함께 강조할 더미(피라미드 짝 등).
    public var partner: PileID?

    public init(action: HintAction, from: PileID? = nil, to: PileID? = nil,
                cardIndex: Int? = nil, partner: PileID? = nil) {
        self.action = action
        self.from = from
        self.to = to
        self.cardIndex = cardIndex
        self.partner = partner
    }
}

/// 힌트가 직전 수의 즉시 역이동을 피할 수 있도록 남기는 최근 이동 기록.
/// 저장 스냅숏에는 넣지 않는다(저장 포맷 불변).
public struct MoveRecord: Equatable, Sendable {
    public var from: PileID
    public var to: PileID
    public var cardIndex: Int
    public var count: Int
    public var cardID: Int

    public init(from: PileID, to: PileID, cardIndex: Int, count: Int, cardID: Int) {
        self.from = from
        self.to = to
        self.cardIndex = cardIndex
        self.count = count
        self.cardID = cardID
    }
}

/// 힌트 후보 한 건. 점수가 같으면 먼저 담긴 후보를 쓴다(결정적).
struct HintCandidate {
    var hint: Hint
    var score: Int
    var cardID: Int?
}

public struct GameSnapshot: Codable, Sendable {
    public var kind: GameKind
    public var piles: [Pile]
    public var score: Int
    public var moves: Int
    public var passes: Int
    public var streak: Int
    public var status: GameStatus
    public var options: GameOptions
    public var seed: UInt64
    public var started: Bool

    public init(kind: GameKind, piles: [Pile], score: Int, moves: Int, passes: Int,
                streak: Int, status: GameStatus, options: GameOptions, seed: UInt64,
                started: Bool) {
        self.kind = kind
        self.piles = piles
        self.score = score
        self.moves = moves
        self.passes = passes
        self.streak = streak
        self.status = status
        self.options = options
        self.seed = seed
        self.started = started
    }
}

public protocol SolitaireGame: AnyObject {
    var kind: GameKind { get }
    var piles: [Pile] { get }
    var score: Int { get }
    var moves: Int { get }
    var passes: Int { get }
    var streak: Int { get }
    var status: GameStatus { get }
    var options: GameOptions { get }
    var seed: UInt64 { get }
    var started: Bool { get }

    func pile(_ id: PileID) -> [Card]
    func topCard(_ id: PileID) -> Card?
    func drawFromStock()
    func movableRun(from: PileID, at index: Int) -> [Card]?
    func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool
    @discardableResult func performMove(from: PileID, at index: Int, to: PileID) -> Bool
    func autoMoveTarget(from: PileID, at index: Int) -> PileID?
    func hint() -> Hint?
    func isSelectable(_ pile: PileID, at index: Int) -> Bool
    func snapshot() -> GameSnapshot
    func restore(_ snapshot: GameSnapshot)
    func refreshStatus()
}

open class BaseGame: SolitaireGame {
    public let kind: GameKind
    public var piles: [Pile]
    public var score: Int = 0
    public var moves: Int = 0
    public var passes: Int = 0
    public var streak: Int = 0
    public var status: GameStatus = .playing
    public var options: GameOptions
    public var seed: UInt64
    public var started: Bool = false

    /// 직전에 성공한 이동. 힌트가 즉시 역이동(A→B→A)을 피하는 데 쓴다.
    /// 저장 스냅숏에는 넣지 않으며 `restore`·스톡 사용에서 지운다.
    public var lastMove: MoveRecord?

    public init(kind: GameKind, piles: [Pile], options: GameOptions, seed: UInt64) {
        self.kind = kind
        self.piles = piles
        self.options = options
        self.seed = seed
    }

    // MARK: 더미 접근

    public func pileIndex(_ id: PileID) -> Int? {
        piles.firstIndex { $0.id == id }
    }

    public func pile(_ id: PileID) -> [Card] {
        guard let i = pileIndex(id) else { return [] }
        return piles[i].cards
    }

    public func topCard(_ id: PileID) -> Card? {
        pile(id).last
    }

    public func isEmpty(_ id: PileID) -> Bool {
        pile(id).isEmpty
    }

    public func count(_ id: PileID) -> Int {
        pile(id).count
    }

    public func setCards(_ id: PileID, _ cards: [Card]) {
        if let i = pileIndex(id) {
            piles[i].cards = cards
        } else {
            piles.append(Pile(id, cards))
        }
    }

    @discardableResult
    public func removeCards(_ id: PileID, startingAt index: Int, count: Int) -> [Card] {
        guard let i = pileIndex(id), index >= 0, index < piles[i].cards.count, count > 0 else {
            return []
        }
        let end = min(piles[i].cards.count, index + count)
        let removed = Array(piles[i].cards[index..<end])
        piles[i].cards.removeSubrange(index..<end)
        return removed
    }

    public func addCards(_ cards: [Card], to id: PileID) {
        guard !cards.isEmpty else { return }
        if let i = pileIndex(id) {
            piles[i].cards.append(contentsOf: cards)
        } else {
            piles.append(Pile(id, cards))
        }
    }

    public func flipTop(_ id: PileID) {
        guard let i = pileIndex(id), let last = piles[i].cards.indices.last else { return }
        if !piles[i].cards[last].isFaceUp {
            piles[i].cards[last].isFaceUp = true
        }
    }

    public func setFaceUp(_ id: PileID, at index: Int, _ faceUp: Bool) {
        guard let i = pileIndex(id), piles[i].cards.indices.contains(index) else { return }
        piles[i].cards[index].isFaceUp = faceUp
    }

    /// 모든 카드가 앞면인 열인지(자동 완성 판단).
    public func allFaceUp(_ id: PileID) -> Bool {
        pile(id).allSatisfy(\.isFaceUp)
    }

    // MARK: 기본 규칙(하위 클래스가 재정의)

    open func drawFromStock() {}
    open func movableRun(from: PileID, at index: Int) -> [Card]? { nil }
    open func canDrop(_ cards: [Card], from: PileID, to: PileID) -> Bool { false }
    @discardableResult
    open func performMove(from: PileID, at index: Int, to: PileID) -> Bool { false }
    open func autoMoveTarget(from: PileID, at index: Int) -> PileID? { nil }
    open func hint() -> Hint? { nil }
    open func isSelectable(_ pile: PileID, at index: Int) -> Bool {
        movableRun(from: pile, at: index) != nil
    }
    open func refreshStatus() {}

    // MARK: 스냅숏

    public func snapshot() -> GameSnapshot {
        GameSnapshot(kind: kind, piles: piles, score: score, moves: moves, passes: passes,
                     streak: streak, status: status, options: options, seed: seed,
                     started: started)
    }

    public func restore(_ snapshot: GameSnapshot) {
        guard snapshot.kind == kind else { return }
        piles = snapshot.piles
        score = snapshot.score
        moves = snapshot.moves
        passes = snapshot.passes
        streak = snapshot.streak
        status = snapshot.status
        options = snapshot.options
        seed = snapshot.seed
        started = snapshot.started
        lastMove = nil
    }

    // MARK: 이동 기록·힌트 후보

    /// 이동을 적용하기 전에 부른다. 옮기는 첫 카드의 id를 남겨 역이동 판별에 쓴다.
    public func recordMove(from: PileID, at index: Int, count: Int = 1, to: PileID) {
        let cards = pile(from)
        guard cards.indices.contains(index) else {
            lastMove = nil
            return
        }
        lastMove = MoveRecord(from: from, to: to, cardIndex: index,
                              count: count, cardID: cards[index].id)
    }

    /// 같은 카드를 방금 온 자리로 곧바로 되돌리는 수인지.
    public func isImmediateReverse(from: PileID, to: PileID, cardID: Int? = nil) -> Bool {
        guard let last = lastMove, from == last.to, to == last.from else { return false }
        guard let cardID else { return true }
        return cardID == last.cardID
    }

    /// 역이동을 걸러 내고 가장 높은 점수의 후보를 고른다.
    func bestCandidate(_ candidates: [HintCandidate]) -> HintCandidate? {
        var best: HintCandidate?
        for candidate in candidates {
            if let from = candidate.hint.from, let to = candidate.hint.to,
               isImmediateReverse(from: from, to: to, cardID: candidate.cardID) {
                continue
            }
            if let current = best {
                if candidate.score > current.score { best = candidate }
            } else {
                best = candidate
            }
        }
        return best
    }

    // MARK: 공통 판정

    public var isWon: Bool { status == .won }

    /// 이동 한 번을 기록한다. 점수는 호출한 쪽에서 더한다.
    public func registerMove(score delta: Int = 0) {
        moves += 1
        score += delta
        started = true
    }

    /// 파운데이션에 올릴 수 있는지(같은 무늬, 다음 랭크).
    public func canPlaceOnFoundation(_ card: Card, _ id: PileID) -> Bool {
        guard id.kind == .foundation else { return false }
        guard let top = topCard(id) else { return card.rank == .ace }
        return top.suit == card.suit && card.rank.rawValue == top.rank.rawValue + 1
    }

    /// 열에 놓을 수 있는지(내림차순 + 반대색).
    public func canPlaceOnTableau(_ card: Card, _ id: PileID) -> Bool {
        guard id.kind == .tableau else { return false }
        guard let top = topCard(id) else { return card.rank == .king }
        return top.isFaceUp && card.rank.rawValue == top.rank.rawValue - 1 && card.isRed != top.isRed
    }

    public func foundationCards(_ count: Int) -> [[Card]] {
        (0..<count).map { pile(PileID(.foundation, $0)) }
    }

    /// 뒤집힌 카드가 있으면 자동으로 뒤집는다(열 이동 뒤).
    public func autoFlipTableau(_ ids: [PileID]) {
        for id in ids { flipTop(id) }
    }
}
