// Collections.swift — 별 클럽 컬렉션(게임별 5개·혼합 8개)과 도전 목록, 진행도.

import Foundation
import MSolitaireKit

// MARK: - 컬렉션 분류

enum CollectionGroup: String, Codable, CaseIterable, Sendable {
    case game
    case mixed

    var titleKey: String {
        switch self {
        case .game: return "collection.group.game"
        case .mixed: return "collection.group.mixed"
        }
    }
}

// MARK: - 도전 정의

struct CollectionChallengeDef: Identifiable, Equatable, Sendable {
    /// `game.klondike#3` 처럼 컬렉션 id + 순번.
    let id: String
    let collectionID: String
    let index: Int
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let goals: [DailyGoal]
    let tier: Int

    var number: Int { index + 1 }

    var ruleKey: String {
        if kind == .klondike {
            return options.klondikeDraw == 3 ? "event.rule.klondike3" : "event.rule.klondike1"
        }
        if kind == .spider {
            switch options.spiderSuits {
            case 2: return "event.rule.spider2"
            case 4: return "event.rule.spider4"
            default: return "event.rule.standard"
            }
        }
        return "event.rule.standard"
    }

    var difficultyKey: String { "collection.difficulty.\(tier)" }

    func evaluate(game: BaseGame, elapsed: Int,
                  usedUndo: Bool, usedHint: Bool) -> DailyResult {
        let met = goals.map {
            $0.isMet(game: game, elapsed: elapsed, usedUndo: usedUndo, usedHint: usedHint)
        }
        let outcome: DailyOutcome = game.status == .won ? .won : .lost
        return DailyResult(outcome: outcome, score: game.score, time: elapsed,
                           moves: game.moves, met: met)
    }
}

// MARK: - 컬렉션 정의

struct CollectionDef: Identifiable, Equatable, Sendable {
    let id: String
    let group: CollectionGroup
    let titleKey: String
    let subtitleKey: String
    let accentHex: String
    let symbol: String
    let unlockLevel: Int
    let challenges: [CollectionChallengeDef]

    var challengeCount: Int { challenges.count }
    /// 컬렉션 전체를 대표하는 난이도(도전 tier 평균). 0=쉬움 … 3=전문가.
    var difficultyTier: Int {
        guard !challenges.isEmpty else { return 0 }
        let total = challenges.reduce(0) { $0 + $1.tier }
        return min(3, max(0, Int((Double(total) / Double(challenges.count)).rounded())))
    }
    /// 도전마다 목표 3개 → 별 최대치.
    var starTarget: Int { challenges.reduce(0) { $0 + $1.goals.count } }
    var crownTarget: Int { challenges.count }
}

// MARK: - 목표 난이도

enum GoalTuning {
    /// 컬렉션 도전용 목표 3개. tier가 높을수록 점수는 높고 시간·이동은 빡빡하다.
    static func make(kind: GameKind, seed: UInt64, tier: Int) -> [DailyGoal] {
        let level = min(max(tier, 0), 3)
        let variation = Int(seed % 3)
        let step: Int
        let baseScore: Int
        let baseTime: Int
        let baseMoves: Int
        switch kind {
        case .klondike:
            baseScore = 500; step = 100; baseTime = 300; baseMoves = 80
        case .freeCell:
            baseScore = 300; step = 50; baseTime = 300; baseMoves = 70
        case .spider:
            baseScore = 550; step = 100; baseTime = 480; baseMoves = 140
        case .pyramid:
            baseScore = 250; step = 100; baseTime = 240; baseMoves = 40
        case .triPeaks:
            baseScore = 200; step = 60; baseTime = 240; baseMoves = 60
        }

        let score = baseScore + variation * step + level * step * 2
        let time = max(90, baseTime + 60 - level * 50 - variation * 10)
        let moves = max(18, baseMoves + 10 - level * 8 - variation * 2)

        let third: DailyGoal
        let pick = Int((seed >> 16) % 4)
        switch level {
        case 0:
            third = pick % 2 == 0 ? .time(time) : .moves(moves)
        case 1:
            switch pick {
            case 0: third = .time(time)
            case 1: third = .moves(moves)
            case 2: third = .noUndo
            default: third = .noHint
            }
        case 2:
            switch pick {
            case 0, 1: third = .noUndo
            case 2: third = .noHint
            default: third = .time(time)
            }
        default:
            third = pick % 2 == 0 ? .noUndo : .noHint
        }
        return [.win, .score(score), third]
    }
}

// MARK: - 카탈로그

enum CollectionCatalog {
    static let all: [CollectionDef] = build()

    static var gameCollections: [CollectionDef] { all.filter { $0.group == .game } }
    static var mixedCollections: [CollectionDef] { all.filter { $0.group == .mixed } }

    private static let index: [String: (CollectionDef, CollectionChallengeDef)] = {
        var map: [String: (CollectionDef, CollectionChallengeDef)] = [:]
        for collection in all {
            for challenge in collection.challenges {
                map[challenge.id] = (collection, challenge)
            }
        }
        return map
    }()

    static func collection(id: String) -> CollectionDef? {
        all.first { $0.id == id }
    }

    static func challenge(id: String) -> (collection: CollectionDef,
                                          challenge: CollectionChallengeDef)? {
        guard let entry = index[id] else { return nil }
        return (entry.0, entry.1)
    }

    // MARK: 생성

    private struct GameSpec {
        let id: String
        let kind: GameKind
        let accent: String
        let symbol: String
    }

    private struct MixedSpec {
        let id: String
        let accent: String
        let symbol: String
        let unlock: Int
        let tier: Int
    }

    private static let gameSpecs: [GameSpec] = [
        GameSpec(id: "game.klondike", kind: .klondike, accent: "#2E7BB5", symbol: "suit.heart.fill"),
        GameSpec(id: "game.spider", kind: .spider, accent: "#6B3FA0", symbol: "circle.hexagongrid.fill"),
        GameSpec(id: "game.freeCell", kind: .freeCell, accent: "#B23A3A", symbol: "crown.fill"),
        GameSpec(id: "game.pyramid", kind: .pyramid, accent: "#C1741F", symbol: "triangle.fill"),
        GameSpec(id: "game.triPeaks", kind: .triPeaks, accent: "#4C8A34", symbol: "mountain.2.fill"),
    ]

    private static let mixedSpecs: [MixedSpec] = [
        MixedSpec(id: "mixed.classic", accent: "#1F6B42", symbol: "suit.club.fill", unlock: 1, tier: 1),
        MixedSpec(id: "mixed.easy", accent: "#3C8A5A", symbol: "leaf.fill", unlock: 1, tier: 0),
        MixedSpec(id: "mixed.anniversary31", accent: "#2B6B2B", symbol: "birthday.cake.fill", unlock: 2, tier: 2),
        MixedSpec(id: "mixed.retro", accent: "#2E7D32", symbol: "gamecontroller.fill", unlock: 3, tier: 1),
        MixedSpec(id: "mixed.dark", accent: "#1C1F26", symbol: "moon.fill", unlock: 4, tier: 2),
        MixedSpec(id: "mixed.autumn", accent: "#A4561C", symbol: "wind", unlock: 5, tier: 1),
        MixedSpec(id: "mixed.worldTour", accent: "#1D5F8A", symbol: "airplane", unlock: 6, tier: 2),
        MixedSpec(id: "mixed.xbox20", accent: "#2F5D3A", symbol: "xbox.logo", unlock: 8, tier: 3),
    ]

    private static func build() -> [CollectionDef] {
        gameSpecs.map { spec in
            let challenges = (0..<8).map { index -> CollectionChallengeDef in
                let tier = index / 3
                let id = "\(spec.id)#\(index)"
                let seed = DailyClock.seed("collection|\(spec.id)|\(index)")
                return CollectionChallengeDef(
                    id: id,
                    collectionID: spec.id,
                    index: index,
                    kind: spec.kind,
                    seed: seed,
                    options: options(kind: spec.kind, index: index),
                    goals: GoalTuning.make(kind: spec.kind, seed: seed, tier: tier),
                    tier: tier)
            }
            return CollectionDef(id: spec.id,
                                 group: .game,
                                 titleKey: "collection.\(spec.id)",
                                 subtitleKey: "collection.\(spec.id).sub",
                                 accentHex: spec.accent,
                                 symbol: spec.symbol,
                                 unlockLevel: 1,
                                 challenges: challenges)
        } + mixedSpecs.map { spec in
            let offset = Int(DailyClock.seed("mix|\(spec.id)") % 5)
            let challenges = (0..<5).map { index -> CollectionChallengeDef in
                let kind = GameKind.allCases[(offset + index) % GameKind.allCases.count]
                let tier = min(3, spec.tier + (index >= 3 ? 1 : 0))
                let id = "\(spec.id)#\(index)"
                let seed = DailyClock.seed("collection|\(spec.id)|\(index)")
                return CollectionChallengeDef(
                    id: id,
                    collectionID: spec.id,
                    index: index,
                    kind: kind,
                    seed: seed,
                    options: options(kind: kind, index: index),
                    goals: GoalTuning.make(kind: kind, seed: seed, tier: tier),
                    tier: tier)
            }
            return CollectionDef(id: spec.id,
                                 group: .mixed,
                                 titleKey: "collection.\(spec.id)",
                                 subtitleKey: "collection.\(spec.id).sub",
                                 accentHex: spec.accent,
                                 symbol: spec.symbol,
                                 unlockLevel: spec.unlock,
                                 challenges: challenges)
        }
    }

    private static func options(kind: GameKind, index: Int) -> GameOptions {
        switch kind {
        case .klondike:
            return GameOptions(klondikeDraw: index % 2 == 0 ? 1 : 3, spiderSuits: 1)
        case .spider:
            return GameOptions(klondikeDraw: 1, spiderSuits: [1, 2, 4][index % 3])
        default:
            return .standard
        }
    }
}

// MARK: - 진행도·저장

struct CollectionProgress: Equatable, Sendable {
    let stars: Int
    let starTarget: Int
    let crowns: Int
    let crownTarget: Int
    let cleared: Int
    let total: Int

    var xp: Double {
        crownTarget == 0 ? 0 : min(1, Double(crowns) / Double(crownTarget))
    }

    var complete: Bool { crownTarget > 0 && crowns >= crownTarget }
}

struct CollectionState: Codable, Equatable, Sendable {
    /// 키: 도전 id(`game.klondike#3`).
    var results: [String: DailyResult] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case results
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        results = try container.decodeIfPresent([String: DailyResult].self,
                                                forKey: .results) ?? [:]
    }

    func result(challengeID: String) -> DailyResult? {
        results[challengeID]
    }

    /// 컬렉션은 재도전을 허용하므로 더 좋은 기록만 남긴다.
    mutating func record(challengeID: String, result: DailyResult) {
        guard let old = results[challengeID] else {
            results[challengeID] = result
            return
        }
        results[challengeID] = Self.better(old, result)
    }

    private static func better(_ a: DailyResult, _ b: DailyResult) -> DailyResult {
        if a.stars != b.stars { return a.stars > b.stars ? a : b }
        let aWon = a.outcome == .won
        let bWon = b.outcome == .won
        if aWon != bWon { return aWon ? a : b }
        return a.score >= b.score ? a : b
    }

    func progress(for collection: CollectionDef) -> CollectionProgress {
        var stars = 0
        var crowns = 0
        var cleared = 0
        for challenge in collection.challenges {
            guard let result = results[challenge.id] else { continue }
            stars += result.stars
            cleared += 1
            if result.outcome == .won { crowns += 1 }
        }
        return CollectionProgress(stars: stars,
                                  starTarget: collection.starTarget,
                                  crowns: crowns,
                                  crownTarget: collection.crownTarget,
                                  cleared: cleared,
                                  total: collection.challengeCount)
    }

    var totalStars: Int { results.values.reduce(0) { $0 + $1.stars } }
    var totalCrowns: Int { results.values.filter { $0.outcome == .won }.count }
    var clearedCount: Int { results.count }
}
