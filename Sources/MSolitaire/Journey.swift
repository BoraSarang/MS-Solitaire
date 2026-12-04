// Journey.swift — 주간 원정대·시즌 트랙·카드 앨범·퍼즐 랩·게임별 랭크.
//
// 모든 판은 날짜/주/퍼즐 id 시드로 고정한다. 주간 단계와 퍼즐은 컬렉션에서
// 승리가 검증된 시드를 그대로 쓰므로 "풀 수 없는 판"이 나오지 않는다.

import Foundation
import MSolitaireKit

// MARK: - 주(월요일 시작)

enum WeekClock {
    /// 해당 날짜가 속한 주의 월요일.
    static func start(day: String, calendar: Calendar = .current) -> String {
        DailyClock.offset(day, by: -DailyClock.weekdayIndex(day, calendar: calendar),
                          calendar: calendar)
    }

    static func end(start weekStart: String, calendar: Calendar = .current) -> String {
        DailyClock.offset(weekStart, by: 6, calendar: calendar)
    }

    static func days(start weekStart: String) -> [String] {
        (0..<7).map { DailyClock.offset(weekStart, by: $0) }
    }

    /// `11/16 – 11/22` / `11월 16일 – 11월 22일`.
    static func rangeDisplay(start weekStart: String,
                             code: String = L10n.shared.code) -> String {
        let end = end(start: weekStart)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: code == "ko" ? "ko_KR" : "en_US")
        formatter.dateFormat = code == "ko" ? "M월 d일" : "MMM d"
        guard let from = DailyClock.date(from: weekStart),
              let to = DailyClock.date(from: end) else { return weekStart }
        return "\(formatter.string(from: from)) – \(formatter.string(from: to))"
    }

    static func monthKey(_ weekStart: String) -> String {
        String(weekStart.prefix(7))
    }
}

// MARK: - 주간 원정대

struct WeeklyStage: Identifiable, Equatable, Sendable {
    let index: Int
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let goals: [DailyGoal]
    let tier: Int

    var id: Int { index }
    var isBoss: Bool { index == WeeklyPlan.stageCount - 1 }
    var number: Int { index + 1 }
    /// 목표 난이도와 실제 판 옵션(넘기기 장수·무늬 수) 중 높은 쪽.
    var difficulty: Int { max(tier, GameDifficulty.tier(for: kind, options: options)) }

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

struct WeeklyPlan: Equatable, Sendable {
    static let stageCount = 5
    static let startingLives = 2

    let weekStart: String
    let stages: [WeeklyStage]

    var weekEnd: String { WeekClock.end(start: weekStart) }

    static func stageID(weekStart: String, stage: Int) -> String {
        "\(weekStart)#\(stage)"
    }

    static func parseStageID(_ id: String) -> (weekStart: String, stage: Int)? {
        let parts = id.split(separator: "#", maxSplits: 1)
        guard parts.count == 2, let stage = Int(parts[1]) else { return nil }
        return (String(parts[0]), stage)
    }

    static func make(weekStart: String) -> WeeklyPlan {
        let ordinal = DailyClock.dayOrdinal(weekStart) / 7
        let offset = ((ordinal % GameKind.allCases.count) + GameKind.allCases.count)
            % GameKind.allCases.count
        let order = (0..<GameKind.allCases.count).map {
            GameKind.allCases[(offset + $0) % GameKind.allCases.count]
        }

        let stages = order.enumerated().map { index, kind -> WeeklyStage in
            let pick = Int(DailyClock.seed("weekly|\(weekStart)|\(index)")
                           % 8)
            let verified = CollectionCatalog.challenge(
                id: "game.\(kind.rawValue)#\(pick)")?.challenge
            let seed = verified?.seed
                ?? DailyClock.seed("weekly-seed|\(weekStart)|\(index)")
            let options = verified?.options ?? .standard
            let tier = min(3, (index + 1) / 2 + (index == stageCount - 1 ? 1 : 0))
            let goals = GoalTuning.make(
                kind: kind,
                seed: DailyClock.seed("weekly-goal|\(weekStart)|\(index)"),
                tier: tier)
            return WeeklyStage(index: index, kind: kind, seed: seed,
                               options: options, goals: goals, tier: tier)
        }
        return WeeklyPlan(weekStart: weekStart, stages: stages)
    }
}

struct WeeklyRun: Codable, Equatable, Sendable {
    var weekStart: String
    var stage: Int = 0
    var lives: Int = WeeklyPlan.startingLives
    /// 단계 index → 결과. 이긴 단계만 별 1개로 센다.
    var results: [Int: DailyResult] = [:]
    var completed = false
    var failed = false
    /// 완료 시 지급한 상자 별(1~3). 주 1회만 지급한다.
    var chestStars = 0

    init(weekStart: String) {
        self.weekStart = weekStart
    }

    private enum CodingKeys: String, CodingKey {
        case weekStart, stage, lives, results, completed, failed, chestStars
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekStart = try c.decodeIfPresent(String.self, forKey: .weekStart) ?? ""
        stage = try c.decodeIfPresent(Int.self, forKey: .stage) ?? 0
        lives = try c.decodeIfPresent(Int.self, forKey: .lives)
            ?? WeeklyPlan.startingLives
        results = try c.decodeIfPresent([Int: DailyResult].self,
                                        forKey: .results) ?? [:]
        completed = try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false
        failed = try c.decodeIfPresent(Bool.self, forKey: .failed) ?? false
        chestStars = try c.decodeIfPresent(Int.self, forKey: .chestStars) ?? 0
    }

    var stageStars: Int { results.values.filter { $0.outcome == .won }.count }
    var stars: Int { stageStars + chestStars }
    var finishedStages: Int { completed ? WeeklyPlan.stageCount : stage }
    var currentStage: Int? {
        guard !completed, !failed, stage < WeeklyPlan.stageCount else { return nil }
        return stage
    }
}

struct WeeklyState: Codable, Equatable, Sendable {
    /// 키: 주 시작일(`yyyy-MM-dd`).
    var runs: [String: WeeklyRun] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case runs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        runs = try c.decodeIfPresent([String: WeeklyRun].self, forKey: .runs) ?? [:]
    }

    func run(weekStart: String) -> WeeklyRun? { runs[weekStart] }

    mutating func ensureRun(weekStart: String) -> WeeklyRun {
        if let run = runs[weekStart] { return run }
        let run = WeeklyRun(weekStart: weekStart)
        runs[weekStart] = run
        return run
    }

    /// 단계 결과를 반영한다. 이기면 다음 단계, 지면 목숨 1 감소.
    @discardableResult
    mutating func record(weekStart: String, stage: Int,
                         result: DailyResult) -> WeeklyRun {
        var run = runs[weekStart] ?? WeeklyRun(weekStart: weekStart)
        guard !run.completed, !run.failed, run.stage == stage else {
            runs[weekStart] = run
            return run
        }
        run.results[stage] = result
        if result.outcome == .won {
            run.stage = stage + 1
            if run.stage >= WeeklyPlan.stageCount {
                run.completed = true
                run.chestStars = 1 + max(0, run.lives)
            }
        } else {
            run.lives = max(0, run.lives - 1)
            if run.lives == 0 { run.failed = true }
        }
        runs[weekStart] = run
        return run
    }

    /// 실패한 주를 1단계부터 다시 시작한다. 완료한 주는 되돌리지 않는다.
    @discardableResult
    mutating func restart(weekStart: String) -> WeeklyRun {
        var run = runs[weekStart] ?? WeeklyRun(weekStart: weekStart)
        guard !run.completed else {
            runs[weekStart] = run
            return run
        }
        run.stage = 0
        run.lives = WeeklyPlan.startingLives
        run.results = [:]
        run.failed = false
        runs[weekStart] = run
        return run
    }

    var totalStars: Int { runs.values.reduce(0) { $0 + $1.stars } }

    /// 주 시작일이 속한 달의 주간 별. 달을 걸친 주는 시작 달로 센다.
    func stars(inMonthOf day: String) -> Int {
        let month = String(day.prefix(7))
        return runs.reduce(0) { total, entry in
            entry.key.hasPrefix(month) ? total + entry.value.stars : total
        }
    }
}

// MARK: - 시즌(월간 트랙)

struct SeasonTier: Identifiable, Equatable, Sendable {
    let index: Int
    let xp: Int
    let stars: Int

    var id: Int { index }
    var number: Int { index + 1 }
}

enum SeasonPlan {
    static let tiers: [SeasonTier] = [
        SeasonTier(index: 0, xp: 40, stars: 2),
        SeasonTier(index: 1, xp: 100, stars: 3),
        SeasonTier(index: 2, xp: 180, stars: 3),
        SeasonTier(index: 3, xp: 280, stars: 4),
        SeasonTier(index: 4, xp: 400, stars: 5),
        SeasonTier(index: 5, xp: 550, stars: 6),
    ]

    static func tier(_ index: Int) -> SeasonTier? {
        tiers.first { $0.index == index }
    }

    static func reached(_ xp: Int) -> Int {
        tiers.filter { xp >= $0.xp }.count
    }

    static func next(after xp: Int) -> SeasonTier? {
        tiers.first { xp < $0.xp }
    }
}

struct SeasonState: Codable, Equatable, Sendable {
    /// 키: 달 시작일(`yyyy-MM-01`) → 수령한 tier index.
    var claimed: [String: Set<Int>] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case claimed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        claimed = try c.decodeIfPresent([String: Set<Int>].self,
                                        forKey: .claimed) ?? [:]
    }

    func isClaimed(month: String, tier: Int) -> Bool {
        claimed[month]?.contains(tier) == true
    }

    func claimedCount(month: String) -> Int {
        claimed[month]?.count ?? 0
    }

    @discardableResult
    mutating func claim(month: String, tier: Int) -> Bool {
        guard SeasonPlan.tier(tier) != nil,
              !isClaimed(month: month, tier: tier) else { return false }
        claimed[month, default: []].insert(tier)
        return true
    }

    /// 이번 달 수령한 보너스 별.
    func bonusStars(month: String) -> Int {
        (claimed[month] ?? []).reduce(0) { total, index in
            total + (SeasonPlan.tier(index)?.stars ?? 0)
        }
    }

    /// 모든 달에서 수령한 보너스 별(별 클럽 합산용).
    var totalStars: Int {
        claimed.values.reduce(0) { total, set in
            total + set.reduce(0) { $0 + (SeasonPlan.tier($1)?.stars ?? 0) }
        }
    }
}

// MARK: - 카드 앨범

struct AlbumCard: Codable, Hashable, Sendable, Identifiable, CustomStringConvertible {
    let suit: Suit
    let rank: Rank

    var id: String { "\(suit.rawValue)|\(rank.rawValue)" }
    var description: String { "\(rank.label)\(suit.symbol)" }

    init(suit: Suit, rank: Rank) {
        self.suit = suit
        self.rank = rank
    }

    init?(id: String) {
        let parts = id.split(separator: "|").compactMap { Int($0) }
        guard parts.count == 2,
              let suit = Suit(rawValue: parts[0]),
              let rank = Rank(rawValue: parts[1]) else { return nil }
        self.suit = suit
        self.rank = rank
    }
}

enum AlbumCatalog {
    static let total = 52
    static let perSuit = 13

    /// 승리할 때마다 앞에서부터 한 장씩 채운다. 순서는 고정이다.
    static let order: [AlbumCard] = {
        var list = Suit.allCases.flatMap { suit in
            Rank.allCases.map { AlbumCard(suit: suit, rank: $0) }
        }
        var rng = SeededRandom(seed: DailyClock.seed("album-order|v1"))
        list.shuffle(using: &rng)
        return list
    }()

    static func cards(for suit: Suit) -> [AlbumCard] {
        order.filter { $0.suit == suit }.sorted { $0.rank.rawValue < $1.rank.rawValue }
    }
}

struct AlbumState: Codable, Equatable, Sendable {
    var cards: Set<String> = []
    /// 13장을 모두 모아 별을 받은 무늬(무늬 rawValue 문자열).
    var rewardedSuits: Set<String> = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case cards, rewardedSuits
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cards = try c.decodeIfPresent(Set<String>.self, forKey: .cards) ?? []
        rewardedSuits = try c.decodeIfPresent(Set<String>.self,
                                              forKey: .rewardedSuits) ?? []
    }

    func isCollected(_ card: AlbumCard) -> Bool { cards.contains(card.id) }

    func count(for suit: Suit) -> Int {
        cards.filter { $0.hasPrefix("\(suit.rawValue)|") }.count
    }

    var collected: Int { cards.count }
    var complete: Bool { collected >= AlbumCatalog.total }

    /// 다음 카드 한 장을 연다. 52장을 다 모았으면 nil.
    @discardableResult
    mutating func unlockNext() -> AlbumCard? {
        guard let next = AlbumCatalog.order.first(where: { !cards.contains($0.id) })
        else { return nil }
        cards.insert(next.id)
        if count(for: next.suit) >= AlbumCatalog.perSuit {
            rewardedSuits.insert(String(next.suit.rawValue))
        }
        return next
    }

    /// 세트 완성 별(무늬당 1) + 전체 완성 별(3).
    var stars: Int {
        rewardedSuits.count + (complete ? 3 : 0)
    }
}

// MARK: - 퍼즐 랩

struct PuzzleDef: Identifiable, Equatable, Sendable {
    let id: String
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let parMoves: Int
    let tier: Int
    let number: Int

    /// 승리·기준 이동 수·힌트 없이 → 별 3개.
    var goals: [DailyGoal] { [.win, .moves(parMoves), .noHint] }
    var titleKey: String { "puzzle.title" }
    /// 표시 난이도는 목표 단계와 실제 판 옵션 중 높은 쪽.
    var difficulty: Int { max(tier, GameDifficulty.tier(for: kind, options: options)) }
    var name: String { LF("puzzle.name", L(kind.titleKey), number) }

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

enum PuzzleCatalog {
    static let perGame = 3

    /// 기준 이동 수(par). `swift run MS-Solitaire --audit-puzzles --depth-penalty 100`로
    /// 실제 엔진 재생 승리를 확인한 경로에 15% 이상 여유를 더해 5단위로 올림했다.
    /// 실측(감점 100) — 클론다이크 134·140·182 · 프리셀 135·108·193 ·
    /// 스파이더 140·177·228 · 피라미드 52·53·56 · 트라이픽스 51·49·43.
    /// 시드·옵션을 바꾸면 감사로 다시 맞춘다.
    private static let pars: [GameKind: [Int]] = [
        .klondike: [155, 165, 210],
        .freeCell: [160, 125, 225],
        .spider: [165, 205, 265],
        .pyramid: [60, 65, 65],
        .triPeaks: [60, 60, 50],
    ]

    static let all: [PuzzleDef] = build()

    private static func build() -> [PuzzleDef] {
        GameKind.allCases.flatMap { kind -> [PuzzleDef] in
            let par = pars[kind] ?? [100, 90, 80]
            return (0..<perGame).map { index in
                let verified = CollectionCatalog.challenge(
                    id: "game.\(kind.rawValue)#\(index)")?.challenge
                let seed = verified?.seed
                    ?? DailyClock.seed("puzzle|\(kind.rawValue)|\(index)")
                return PuzzleDef(id: "puzzle.\(kind.rawValue)#\(index)",
                                 kind: kind,
                                 seed: seed,
                                 options: verified?.options ?? .standard,
                                 parMoves: par[min(index, par.count - 1)],
                                 tier: min(3, index),
                                 number: index + 1)
            }
        }
    }

    private static let index: [String: PuzzleDef] = {
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    }()

    static func puzzle(id: String) -> PuzzleDef? { index[id] }

    static func puzzles(for kind: GameKind) -> [PuzzleDef] {
        all.filter { $0.kind == kind }
    }
}

struct PuzzleState: Codable, Equatable, Sendable {
    var results: [String: DailyResult] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case results
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = try c.decodeIfPresent([String: DailyResult].self,
                                        forKey: .results) ?? [:]
    }

    func result(id: String) -> DailyResult? { results[id] }

    mutating func record(puzzleID: String, result: DailyResult) {
        guard let old = results[puzzleID] else {
            results[puzzleID] = result
            return
        }
        results[puzzleID] = Self.better(old, result)
    }

    private static func better(_ a: DailyResult, _ b: DailyResult) -> DailyResult {
        if a.stars != b.stars { return a.stars > b.stars ? a : b }
        let aWon = a.outcome == .won
        let bWon = b.outcome == .won
        if aWon != bWon { return aWon ? a : b }
        if aWon && bWon && a.moves != b.moves { return a.moves < b.moves ? a : b }
        return a.score >= b.score ? a : b
    }

    var solvedCount: Int { results.values.filter { $0.outcome == .won }.count }
    var parCount: Int {
        results.values.filter { $0.outcome == .won && $0.met.count > 1 && $0.met[1] }.count
    }
    var totalStars: Int { results.values.reduce(0) { $0 + $1.stars } }
}

// MARK: - 게임별 랭크

enum GameRank {
    static let thresholds = [0, 3, 8, 15, 30, 50]
    static let maxLevel = thresholds.count - 1

    static func level(wins: Int) -> Int {
        var result = 0
        for (index, need) in thresholds.enumerated() where wins >= need {
            result = index
        }
        return result
    }

    static func titleKey(_ level: Int) -> String {
        "rank.\(min(max(level, 0), maxLevel))"
    }

    static func icon(_ level: Int) -> String {
        switch level {
        case 0: return "person.fill"
        case 1: return "shield.fill"
        case 2: return "shield.lefthalf.filled"
        case 3: return "medal.fill"
        case 4: return "star.circle.fill"
        default: return "diamond.fill"
        }
    }

    /// 다음 랭크까지 남은 승리 수. 최고면 nil.
    static func winsToNext(_ wins: Int) -> (remaining: Int, level: Int)? {
        let level = level(wins: wins)
        guard level < maxLevel else { return nil }
        return (thresholds[level + 1] - wins, level + 1)
    }
}

// MARK: - 화면 탭

enum JourneyTab: String, CaseIterable, Identifiable, Sendable {
    case climb
    case weekly
    case season
    case album
    case puzzles
    case retry

    var id: String { rawValue }
    var titleKey: String { "journey.tab.\(rawValue)" }

    var icon: String {
        switch self {
        case .climb: return "figure.stairs"
        case .weekly: return "flag.2.crossed"
        case .season: return "calendar.badge.clock"
        case .album: return "rectangle.stack.fill"
        case .puzzles: return "puzzlepiece.extension"
        case .retry: return "arrow.clockwise.circle"
        }
    }
}

extension Suit {
    /// 화면 표시용 무늬 이름 키.
    var nameKey: String {
        switch self {
        case .clubs: return "suit.clubs"
        case .diamonds: return "suit.diamonds"
        case .hearts: return "suit.hearts"
        case .spades: return "suit.spades"
        }
    }
}
