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

    var difficultyKey: String { "difficulty.\(tier)" }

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
    /// 이동 목표는 각 게임의 이론 최소 이동 수보다 넉넉하게 잡아 실제로 달성 가능하게 한다.
    static func make(kind: GameKind, seed: UInt64, tier: Int) -> [DailyGoal] {
        let level = min(max(tier, 0), 3)
        let variation = Int(seed % 3)

        let score: Int
        let time: Int
        let moves: Int
        switch kind {
        case .klondike:
            score = min(700, 450 + level * 80 + variation * 20)
            time = max(180, 420 - level * 50 - variation * 10)
            // 감사 실측 경로 143수(+15% → 165수)를 tier 0 전 변형이 넘도록 잡는다.
            moves = max(85, 175 - level * 15 - variation * 5)
        case .freeCell:
            // 프리셀은 카드 52장을 모두 올리면 정확히 520점이 상한이다.
            score = min(500, 380 + level * 40 + variation * 10)
            time = max(180, 420 - level * 50 - variation * 10)
            // 감사 실측 경로 111수(+15% → 130수)를 tier 0 전 변형이 넘도록 잡는다.
            moves = max(60, 145 - level * 12 - variation * 4)
        case .spider:
            score = min(1_100, 800 + level * 80 + variation * 20)
            time = max(300, 600 - level * 60 - variation * 10)
            moves = max(150, 230 - level * 25 - variation * 8)
        case .pyramid:
            score = min(520, 300 + level * 70 + variation * 15)
            time = max(150, 300 - level * 40 - variation * 10)
            moves = max(22, 40 - level * 5 - variation)
        case .triPeaks:
            score = min(650, 380 + level * 70 + variation * 20)
            time = max(150, 300 - level * 40 - variation * 10)
            // 트라이픽스는 카드 52장을 한 장씩 걷으므로 52이동이 이론 최소다.
            moves = max(54, 82 - level * 8 - variation * 2)
        case .golf:
            score = min(300, 220 + level * 20 + variation * 5)
            time = max(150, 300 - level * 40 - variation * 10)
            moves = max(36, 52 - level * 4 - variation)
        case .yukon:
            score = min(560, 420 + level * 35 + variation * 10)
            time = max(240, 480 - level * 50 - variation * 10)
            moves = max(90, 160 - level * 15 - variation * 5)
        }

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

    /// 감사(`--audit-collections`)에서 승리가 확인된 시드. 비어 있으면 기본 해시 시드를 쓴다.
    private static let verifiedSeeds: [String: UInt64] = [
        "game.klondike#0": 6535464107062365105,
        "game.klondike#1": 6535465206573993315,
        "game.klondike#2": 6535466306085621527,
        "game.klondike#3": 6535467405597249737,
        "game.klondike#4": 6535468505108877950,
        "game.klondike#5": 6535469604620506162,
        "game.klondike#6": 6535470704132134371,
        "game.klondike#7": 6535471803643762582,
        "game.spider#0": 331836950200639744,
        "game.spider#1": 331838049712267955,
        "game.spider#2": 331839149223896169,
        "game.spider#3": 331840248735524377,
        "game.spider#4": 331841348247152588,
        "game.spider#5": 331842447758780800,
        "game.spider#6": 331843547270409010,
        "game.spider#7": 331844646782037221,
        "game.freeCell#0": 3995941177287178031,
        "game.freeCell#1": 3995940077775549820,
        "game.freeCell#2": 3995943376310434453,
        "game.freeCell#3": 3995942276798806242,
        "game.freeCell#4": 3995936779240665188,
        "game.freeCell#5": 3995935679729036976,
        "game.freeCell#6": 3995938978263921609,
        "game.freeCell#7": 3995937878752293398,
        "game.pyramid#0": 1733465092872656137,
        "game.pyramid#1": 1733463993361027924,
        "game.pyramid#2": 1733467291895912558,
        "game.pyramid#3": 1733466192384284347,
        "game.pyramid#4": 1733460694826143291,
        "game.pyramid#5": 1733459595314515081,
        "game.pyramid#6": 1733462893849399713,
        "game.pyramid#7": 1733461794337771502,
        "game.triPeaks#0": 3933090214322102530,
        "game.triPeaks#1": 3933091313833730741,
        "game.triPeaks#2": 3933088015298846110,
        "game.triPeaks#3": 3933089114810474319,
        "game.triPeaks#4": 3933085816275589687,
        "game.triPeaks#5": 3933086915787217897,
        "game.triPeaks#6": 3933083617252333264,
        "game.triPeaks#7": 3933084716763961475,
        "mixed.classic#0": 14695019582411546980,
        "mixed.classic#1": 14695020681923175191,
        "mixed.classic#2": 14695021781434803402,
        "mixed.classic#3": 14695022880946431618,
        "mixed.classic#4": 14695015184365034136,
        "mixed.easy#0": 740841959043357188,
        "mixed.easy#1": 740843058554985397,
        "mixed.easy#2": 740839760020100764,
        "mixed.easy#3": 740840859531728975,
        "mixed.easy#4": 740837560996844347,
        "mixed.anniversary31#0": 2553760268577351010,
        "mixed.anniversary31#1": 2553761368088979223,
        "mixed.anniversary31#2": 2553758069554094589,
        "mixed.anniversary31#3": 2553759169065722801,
        "mixed.anniversary31#4": 2553755870530838167,
        "mixed.retro#0": 8074933949412076148,
        "mixed.retro#1": 8074935048923704360,
        "mixed.retro#2": 8074936148435332570,
        "mixed.retro#3": 8074937247946960783,
        "mixed.retro#4": 8074929551365563304,
        "mixed.dark#0": 11936194944512074026,
        "mixed.dark#1": 11936196044023702245,
        "mixed.dark#2": 11936197143535330447,
        "mixed.dark#3": 11936198243046958657,
        "mixed.dark#4": 11936199342558586872,
        "mixed.autumn#0": 5365209570801805575,
        "mixed.autumn#1": 5365210670313433788,
        "mixed.autumn#2": 5365207371778549153,
        "mixed.autumn#3": 5365208471290177363,
        "mixed.autumn#4": 5365213968848318418,
        "mixed.worldTour#0": 16748044349662507131,
        "mixed.worldTour#1": 16748045449174135347,
        "mixed.worldTour#2": 16748042150639250708,
        "mixed.worldTour#3": 16748043250150878919,
        "mixed.worldTour#4": 16748039951615994286,
        "mixed.xbox20#0": 9226559897943797799,
        "mixed.xbox20#1": 9226558798432169590,
        "mixed.xbox20#2": 9226562096967054221,
        "mixed.xbox20#3": 9226560997455426012,
        "mixed.xbox20#4": 9226555499897284955,
    ]

    /// 저장된 도전 id에 감사 확인 시드가 있는지.
    static func hasVerifiedSeed(_ id: String) -> Bool { verifiedSeeds[id] != nil }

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
                let originalSeed = DailyClock.seed("collection|\(spec.id)|\(index)")
                let seed = verifiedSeeds[id] ?? originalSeed
                return CollectionChallengeDef(
                    id: id,
                    collectionID: spec.id,
                    index: index,
                    kind: spec.kind,
                    seed: seed,
                    options: options(kind: spec.kind, index: index),
                    goals: GoalTuning.make(kind: spec.kind, seed: originalSeed, tier: tier),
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
                let originalSeed = DailyClock.seed("collection|\(spec.id)|\(index)")
                let seed = verifiedSeeds[id] ?? originalSeed
                return CollectionChallengeDef(
                    id: id,
                    collectionID: spec.id,
                    index: index,
                    kind: kind,
                    seed: seed,
                    options: options(kind: kind, index: index),
                    goals: GoalTuning.make(kind: kind, seed: originalSeed, tier: tier),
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
            // 4무늬 판은 경계 안의 탐색으로 승리를 보장하지 못해 컬렉션에서는 1·2무늬만 쓴다.
            // 자유 플레이에서는 설정에서 4무늬를 그대로 고를 수 있다.
            return GameOptions(klondikeDraw: 1, spiderSuits: [1, 2, 2][index % 3])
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
