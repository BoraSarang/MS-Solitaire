// DailyExtras.swift — 오늘의 보물·임무·변형 모델.
//
// 세 기능 모두 날짜 시드로 고정해 같은 날에는 누구나 같은 목표를 본다.
// 저장은 `daily.json`의 DailyState 확장 필드에만 한다(별도 파일 없음).

import Foundation
import MSolitaireKit

// MARK: - 오늘의 보물

struct TreasureKey: Codable, Hashable, Sendable, CustomStringConvertible {
    let suit: Suit
    let rank: Rank

    var description: String { "\(rank.label)\(suit.symbol)" }
}

/// 날짜·게임마다 금테 카드 3장. 승리 시 3장을 모두 없애면 별 1개.
struct TreasureHunt: Equatable, Sendable {
    static let count = 3

    let day: String
    let kind: GameKind
    let keys: [TreasureKey]

    static func make(day: String, kind: GameKind, options: GameOptions) -> TreasureHunt {
        let suits: [Suit]
        switch kind {
        case .spider:
            switch options.spiderSuits {
            case 1: suits = [.spades]
            case 2: suits = [.spades, .hearts]
            default: suits = Suit.allCases
            }
        default:
            suits = Suit.allCases
        }

        let suitKey = kind == .spider ? "\(options.spiderSuits)" : "all"
        let seed = DailyClock.seed("treasure|\(day)|\(kind.rawValue)|\(suitKey)")
        var rng = SeededRandom(seed: seed)
        var candidates = suits.flatMap { suit in
            Rank.allCases.map { TreasureKey(suit: suit, rank: $0) }
        }
        candidates.shuffle(using: &rng)

        // 랭크가 겹치지 않게 3장을 고른다. 후보는 항상 13장 이상이라 실패하지 않는다.
        var keys: [TreasureKey] = []
        var usedRanks = Set<Rank>()
        for key in candidates where keys.count < Self.count {
            if usedRanks.insert(key.rank).inserted { keys.append(key) }
        }
        for key in candidates where keys.count < Self.count {
            if !keys.contains(key) { keys.append(key) }
        }
        return TreasureHunt(day: day, kind: kind, keys: Array(keys.prefix(Self.count)))
    }

    func isTreasure(_ card: Card) -> Bool {
        keys.contains { $0.suit == card.suit && $0.rank == card.rank }
    }

    /// 수집 판정: 파운데이션에 도달했거나, 판에서 완전히 사라졌다.
    /// (스파이더 세트·피라미드/트라이픽스 제거는 판에서 사라지는 방식이다.)
    func collectedKeys(in game: BaseGame) -> Set<TreasureKey> {
        let foundation = (0..<8).flatMap { game.pile(PileID(.foundation, $0)) }
        let all = game.piles.flatMap(\.cards)
        var found = Set<TreasureKey>()
        for key in keys {
            let onFoundation = foundation.contains { $0.suit == key.suit && $0.rank == key.rank }
            let stillInPlay = all.contains { $0.suit == key.suit && $0.rank == key.rank }
            if onFoundation || !stillInPlay { found.insert(key) }
        }
        return found
    }

    func collectedCount(in game: BaseGame) -> Int {
        collectedKeys(in: game).count
    }
}

// MARK: - 오늘의 임무

enum MissionKind: String, Codable, CaseIterable, Sendable {
    case wins2
    case clean1
    case noHint1
    case plays3
    case score2000
    case daily1
    case event1
    case treasure1
    case twist1

    var target: Int {
        switch self {
        case .wins2: return 2
        case .plays3: return 3
        case .score2000: return 2_000
        default: return 1
        }
    }

    var titleKey: String { "mission.\(rawValue).title" }
    var detailKey: String { "mission.\(rawValue).detail" }

    var icon: String {
        switch self {
        case .wins2: return "trophy.fill"
        case .clean1: return "hand.raised.fill"
        case .noHint1: return "lightbulb.slash.fill"
        case .plays3: return "rectangle.stack.fill"
        case .score2000: return "chart.line.uptrend.xyaxis"
        case .daily1: return "calendar.badge.checkmark"
        case .event1: return "sparkles"
        case .treasure1: return "diamond.fill"
        case .twist1: return "wand.and.stars"
        }
    }

    var isCore: Bool {
        switch self {
        case .wins2, .plays3, .score2000: return true
        default: return false
        }
    }
}

struct Mission: Identifiable, Equatable, Sendable {
    let kind: MissionKind

    var id: String { kind.rawValue }
    var target: Int { kind.target }
}

struct MissionPlan: Equatable, Sendable {
    static let count = 3

    let day: String
    let missions: [Mission]

    static func make(day: String) -> MissionPlan {
        var rng = SeededRandom(seed: DailyClock.seed("mission|\(day)"))
        let cores: [MissionKind] = [.wins2, .plays3, .score2000]
        let extras: [MissionKind] = [.clean1, .noHint1, .daily1,
                                     .event1, .treasure1, .twist1]
        let core = cores[Int(rng.next() % UInt64(cores.count))]
        var pool = extras
        pool.shuffle(using: &rng)
        let picked = [core] + Array(pool.prefix(2))
        return MissionPlan(day: day, missions: picked.map { Mission(kind: $0) })
    }

    func progress(_ kind: MissionKind, missions: MissionDay,
                  daily: DailyState, today: String) -> Int {
        switch kind {
        case .wins2: return missions.wins
        case .clean1: return missions.cleanWins
        case .noHint1: return missions.noHintWins
        case .plays3: return missions.finished
        case .score2000: return missions.score
        case .daily1: return missions.dailyWins
        case .event1: return missions.eventWins
        case .treasure1: return daily.treasureCount(on: today)
        case .twist1: return daily.twists[today] == true ? 1 : 0
        }
    }
}

struct MissionDay: Codable, Equatable, Sendable {
    var finished = 0
    var wins = 0
    var cleanWins = 0
    var noHintWins = 0
    var score = 0
    var dailyWins = 0
    var eventWins = 0

    init() {}

    private enum CodingKeys: String, CodingKey {
        case finished, wins, cleanWins, noHintWins, score, dailyWins, eventWins
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        finished = try c.decodeIfPresent(Int.self, forKey: .finished) ?? 0
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        cleanWins = try c.decodeIfPresent(Int.self, forKey: .cleanWins) ?? 0
        noHintWins = try c.decodeIfPresent(Int.self, forKey: .noHintWins) ?? 0
        score = try c.decodeIfPresent(Int.self, forKey: .score) ?? 0
        dailyWins = try c.decodeIfPresent(Int.self, forKey: .dailyWins) ?? 0
        eventWins = try c.decodeIfPresent(Int.self, forKey: .eventWins) ?? 0
    }
}

// MARK: - 오늘의 변형

enum DailyTwist: String, Codable, CaseIterable, Sendable, Equatable {
    case noUndo
    case noHint
    case timeLimit
    case cleanSheet

    static let timeLimitSeconds = 12 * 60

    static func make(day: String) -> DailyTwist {
        let all = DailyTwist.allCases
        let index = Int(DailyClock.seed("twist|\(day)") % UInt64(all.count))
        return all[index]
    }

    var titleKey: String { "twist.\(rawValue).title" }
    var detailKey: String { "twist.\(rawValue).detail" }

    var icon: String {
        switch self {
        case .noUndo: return "arrow.uturn.backward.circle"
        case .noHint: return "lightbulb.slash"
        case .timeLimit: return "timer"
        case .cleanSheet: return "checkmark.seal"
        }
    }

    var blocksUndo: Bool { self == .noUndo }
    var blocksHint: Bool { self == .noHint }
    var timeLimit: Int? { self == .timeLimit ? Self.timeLimitSeconds : nil }

    /// 승리한 판에서만 달성으로 본다.
    func isMet(won: Bool, elapsed: Int, usedUndo: Bool, usedHint: Bool) -> Bool {
        guard won else { return false }
        switch self {
        case .noUndo: return !usedUndo
        case .noHint: return !usedHint
        case .timeLimit: return elapsed <= Self.timeLimitSeconds
        case .cleanSheet: return !usedUndo && !usedHint
        }
    }
}
