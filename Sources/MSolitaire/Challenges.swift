// Challenges.swift — 날짜 고정 판, 목표, 일일 결과, 오늘의 이벤트 모델.

import Foundation
import MSolitaireKit

// MARK: - 날짜

enum DailyClock {
    /// 로컬 달력 기준 `yyyy-MM-dd`.
    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d",
                      parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    static func todayKey(calendar: Calendar = .current) -> String {
        dayKey(for: Date(), calendar: calendar)
    }

    static func date(from day: String, calendar: Calendar = .current) -> Date? {
        let numbers = day.split(separator: "-").compactMap { Int($0) }
        guard numbers.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: numbers[0],
                                                  month: numbers[1],
                                                  day: numbers[2]))
    }

    static func offset(_ day: String, by days: Int, calendar: Calendar = .current) -> String {
        guard let date = date(from: day, calendar: calendar),
              let moved = calendar.date(byAdding: .day, value: days, to: date) else {
            return day
        }
        return dayKey(for: moved, calendar: calendar)
    }

    /// 1970-01-01 이후 지난 날짜 수. 게임·이벤트 종류를 돌리는 데 쓴다.
    static func dayOrdinal(_ day: String, calendar: Calendar = .current) -> Int {
        guard let date = date(from: day, calendar: calendar) else { return 0 }
        return calendar.dateComponents([.day],
                                       from: Date(timeIntervalSince1970: 0),
                                       to: date).day ?? 0
    }

    static func recentDays(endingOn day: String, count: Int,
                           calendar: Calendar = .current) -> [String] {
        (0..<count).reversed().map { offset(day, by: -$0, calendar: calendar) }
    }

    static func dayOfMonth(_ day: String) -> Int {
        Int(day.split(separator: "-").last ?? "0") ?? 0
    }

    // MARK: 달력 이동

    /// 해당 날짜가 속한 달의 1일.
    static func startOfMonth(_ day: String, calendar: Calendar = .current) -> String {
        guard let date = date(from: day, calendar: calendar),
              let interval = calendar.dateInterval(of: .month, for: date) else { return day }
        return dayKey(for: interval.start, calendar: calendar)
    }

    /// 달 단위 이동. 결과는 이동한 달의 1일이다.
    static func addMonths(_ day: String, by months: Int,
                          calendar: Calendar = .current) -> String {
        guard let date = date(from: day, calendar: calendar),
              let moved = calendar.date(byAdding: .month, value: months, to: date) else {
            return day
        }
        return startOfMonth(dayKey(for: moved, calendar: calendar), calendar: calendar)
    }

    /// 해당 달의 모든 날짜(1일…말일).
    static func days(inMonthOf day: String, calendar: Calendar = .current) -> [String] {
        guard let date = date(from: day, calendar: calendar),
              let range = calendar.range(of: .day, in: .month, for: date) else { return [] }
        let first = startOfMonth(day, calendar: calendar)
        return range.map { offset(first, by: $0 - 1, calendar: calendar) }
    }

    /// 월요일=0 … 일요일=6.
    static func weekdayIndex(_ day: String, calendar: Calendar = .current) -> Int {
        guard let date = date(from: day, calendar: calendar) else { return 0 }
        return (calendar.component(.weekday, from: date) + 5) % 7
    }

    /// 월요일부터 일요일까지의 짧은 요일 이름.
    static func weekdaySymbols(code: String = L10n.shared.code,
                               calendar: Calendar = .current) -> [String] {
        var cal = calendar
        cal.locale = Locale(identifier: code == "ko" ? "ko_KR" : "en_US")
        let symbols = cal.shortWeekdaySymbols
        guard symbols.count == 7 else { return ["M", "T", "W", "T", "F", "S", "S"] }
        return (1...7).map { symbols[$0 % 7] }
    }

    /// `2026년 11월` / `November 2026`.
    static func monthDisplay(_ day: String, code: String = L10n.shared.code) -> String {
        guard let date = date(from: day) else { return day }
        return formatter(code: code, format: code == "ko" ? "yyyy년 M월" : "MMMM yyyy")
            .string(from: date)
    }

    /// 날짜+게임으로 만드는 안정적인 시드(FNV-1a 64).
    static func seed(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash == 0 ? 1 : hash
    }

    static func display(day: String, code: String = L10n.shared.code) -> String {
        guard let date = date(from: day) else { return day }
        return formatter(code: code, format: code == "ko" ? "M월 d일 (E)" : "MMM d (EEE)")
            .string(from: date)
    }

    /// DateFormatter는 만들 때 비용이 커서 언어·형식별로 한 번만 만든다.
    /// 날짜 표시는 메인 스레드에서만 쓰지만, 테스트가 병렬로 돌아도 안전하게 잠근다.
    private static let formatterLock = NSLock()
    private static var formatterCache: [String: DateFormatter] = [:]

    private static func formatter(code: String, format: String) -> DateFormatter {
        let key = "\(code)|\(format)"
        formatterLock.lock()
        defer { formatterLock.unlock() }
        if let cached = formatterCache[key] { return cached }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: code == "ko" ? "ko_KR" : "en_US")
        formatter.dateFormat = format
        formatterCache[key] = formatter
        return formatter
    }
}

// MARK: - 목표

enum DailyGoal: Equatable, Sendable {
    case win
    case score(Int)
    case time(Int)
    case moves(Int)
    case noUndo
    case noHint

    func isMet(game: BaseGame, elapsed: Int, usedUndo: Bool, usedHint: Bool) -> Bool {
        switch self {
        case .win:
            return game.status == .won
        case .score(let target):
            return game.score >= target
        case .time(let limit):
            return elapsed <= limit
        case .moves(let limit):
            return game.moves <= limit
        case .noUndo:
            return !usedUndo
        case .noHint:
            return !usedHint
        }
    }

    var label: String {
        switch self {
        case .win:
            return L("daily.goal.win")
        case .score(let value):
            return LF("daily.goal.score", value)
        case .time(let seconds):
            return LF("daily.goal.time", seconds / 60, seconds % 60)
        case .moves(let value):
            return LF("daily.goal.moves", value)
        case .noUndo:
            return L("daily.goal.noUndo")
        case .noHint:
            return L("daily.goal.noHint")
        }
    }

    var shortLabel: String {
        switch self {
        case .win:
            return L("daily.goal.win.short")
        case .score(let value):
            return LF("daily.goal.score.short", value)
        case .time(let seconds):
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        case .moves(let value):
            return LF("daily.goal.moves.short", value)
        case .noUndo:
            return L("daily.goal.noUndo.short")
        case .noHint:
            return L("daily.goal.noHint.short")
        }
    }
}

// MARK: - 일일 챌린지

struct DailyChallenge: Equatable, Sendable {
    let day: String
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let goals: [DailyGoal]
    /// 0=쉬움 … 3=전문가. 목표 강도에서 계산한다.
    let difficultyTier: Int

    static func make(day: String, kind: GameKind) -> DailyChallenge {
        let seed = DailyClock.seed("daily|\(day)|\(kind.rawValue)")
        let built = makeGoalsAndTier(kind: kind, seed: seed, event: false)
        return DailyChallenge(day: day,
                              kind: kind,
                              seed: seed,
                              options: kind.defaultOptions,
                              goals: built.goals,
                              difficultyTier: built.tier)
    }

    func evaluate(game: BaseGame, elapsed: Int,
                  usedUndo: Bool, usedHint: Bool) -> DailyResult {
        let met = goals.map { $0.isMet(game: game, elapsed: elapsed,
                                       usedUndo: usedUndo, usedHint: usedHint) }
        let outcome: DailyOutcome = game.status == .won ? .won : .lost
        return DailyResult(outcome: outcome, score: game.score, time: elapsed,
                           moves: game.moves, met: met)
    }

    static func makeGoals(kind: GameKind, seed: UInt64, event: Bool) -> [DailyGoal] {
        makeGoalsAndTier(kind: kind, seed: seed, event: event).goals
    }

    /// 목표와 함께 표시용 난이도(0~3)를 만든다.
    static func makeGoalsAndTier(kind: GameKind, seed: UInt64,
                                 event: Bool) -> (goals: [DailyGoal], tier: Int) {
        let variation = Int(seed % 4)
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
        case .golf:
            baseScore = 250; step = 50; baseTime = 240; baseMoves = 45
        case .yukon:
            baseScore = 500; step = 100; baseTime = 360; baseMoves = 120
        }

        var score = baseScore + variation * step
        var time = baseTime + variation * 60
        var moves = baseMoves + variation * 10
        if event {
            score += step
            time = max(120, time - 60)
            moves = max(25, moves - 10)
        }

        let third: DailyGoal
        if event {
            switch (seed >> 24) % 3 {
            case 0: third = .time(time)
            case 1: third = .moves(moves)
            default: third = .noHint
            }
        } else {
            switch (seed >> 16) % 4 {
            case 0: third = .noUndo
            case 1: third = .noHint
            case 2: third = .time(time)
            default: third = .moves(moves)
            }
        }
        var tier = variation + (event ? 1 : 0)
        switch third {
        case .noUndo, .noHint: tier += 1
        default: break
        }
        return ([.win, .score(score), third], min(3, tier))
    }
}

// MARK: - 오늘의 이벤트

struct DailyEvent: Equatable, Sendable {
    let day: String
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let goals: [DailyGoal]
    let titleIndex: Int
    let ruleKey: String
    /// 0=쉬움 … 3=전문가. 목표와 게임 옵션 강도를 함께 반영한다.
    let difficultyTier: Int

    var titleKey: String { "event.title.\(titleIndex)" }

    static func make(day: String) -> DailyEvent {
        let ordinal = DailyClock.dayOrdinal(day)
        let count = GameKind.allCases.count
        let index = ((ordinal % count) + count) % count
        let kind = GameKind.allCases[index]
        let seed = DailyClock.seed("event|\(day)|\(kind.rawValue)")

        var options = kind.defaultOptions
        var ruleKey = "event.rule.standard"
        switch kind {
        case .klondike:
            options = GameOptions(klondikeDraw: ordinal % 2 == 0 ? 3 : 1,
                                  spiderSuits: 1)
            ruleKey = options.klondikeDraw == 3 ? "event.rule.klondike3"
                                               : "event.rule.klondike1"
        case .spider:
            let suits = [2, 4, 1][((ordinal % 3) + 3) % 3]
            options = GameOptions(klondikeDraw: 1, spiderSuits: suits)
            ruleKey = suits == 2 ? "event.rule.spider2"
                                : (suits == 4 ? "event.rule.spider4" : "event.rule.standard")
        default:
            break
        }

        let built = DailyChallenge.makeGoalsAndTier(kind: kind,
                                                    seed: seed ^ 0x9E37_79B9_7F4A_7C15,
                                                    event: true)
        let optionBump: Int
        switch kind {
        case .klondike:
            optionBump = options.klondikeDraw == 3 ? 1 : 0
        case .spider:
            optionBump = options.spiderSuits == 4 ? 2 : (options.spiderSuits == 2 ? 1 : 0)
        default:
            optionBump = 0
        }

        return DailyEvent(day: day,
                          kind: kind,
                          seed: seed,
                          options: options,
                          goals: built.goals,
                          titleIndex: index,
                          ruleKey: ruleKey,
                          difficultyTier: min(3, built.tier + optionBump))
    }

    func evaluate(game: BaseGame, elapsed: Int,
                  usedUndo: Bool, usedHint: Bool) -> DailyResult {
        let met = goals.map { $0.isMet(game: game, elapsed: elapsed,
                                       usedUndo: usedUndo, usedHint: usedHint) }
        let outcome: DailyOutcome = game.status == .won ? .won : .lost
        return DailyResult(outcome: outcome, score: game.score, time: elapsed,
                           moves: game.moves, met: met)
    }
}

// MARK: - 결과·저장

enum DailyOutcome: String, Codable, Sendable {
    case won
    case lost
    case abandoned
}

struct DailyResult: Codable, Equatable, Sendable {
    var outcome: DailyOutcome
    var score: Int
    var time: Int
    var moves: Int
    /// 목표 3개의 달성 여부.
    var met: [Bool]

    var stars: Int { met.filter { $0 }.count }

    static func abandoned(score: Int, time: Int, moves: Int) -> DailyResult {
        DailyResult(outcome: .abandoned, score: score, time: time,
                    moves: moves, met: [false, false, false])
    }
}

/// 달력에 표시할 하루치 진행 상태.
enum DailyDayStatus: String, Sendable {
    /// 아무 기록 없음.
    case none
    /// 도전했지만 이긴 판이 없음(실패·기권).
    case failed
    /// 일부 게임만 이김.
    case partial
    /// 모든 게임을 이김.
    case cleared
}

struct DailyDaySummary: Equatable, Sendable {
    let day: String
    /// 기록이 있는 게임 수(0…5).
    let played: Int
    /// 이긴 게임 수(0…5).
    let wins: Int
    /// 이기지 못한 게임 수(실패 + 기권).
    let failed: Int
    /// 그중 기권한 게임 수.
    let abandoned: Int
    /// 게임 + 이벤트에서 얻은 별.
    let stars: Int
    let eventPlayed: Bool
    let eventWon: Bool
    let eventFailed: Bool

    var status: DailyDayStatus {
        if played == 0 && !eventPlayed { return .none }
        if wins == GameKind.allCases.count { return .cleared }
        if wins > 0 || eventWon { return .partial }
        return .failed
    }

    var passed: Bool { wins > 0 || eventWon }
}

struct DailyState: Codable, Equatable, Sendable {
    /// 키: `yyyy-MM-dd|kind`.
    var daily: [String: DailyResult] = [:]
    /// 키: `yyyy-MM-dd` (오늘의 이벤트).
    var events: [String: DailyResult] = [:]
    /// 보물 3/3을 완성한 날짜·게임. 키: `yyyy-MM-dd|kind`.
    var treasures: [String: Bool] = [:]
    /// 변형을 달성한 날짜. 키: `yyyy-MM-dd`.
    var twists: [String: Bool] = [:]
    /// 날짜별 임무 진행 카운터. 키: `yyyy-MM-dd`.
    var missions: [String: MissionDay] = [:]
    /// 임무 3개를 모두 완료해 별을 받은 날짜.
    var missionRewardDays: Set<String> = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case daily, events, treasures, twists, missions, missionRewardDays
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        daily = try container.decodeIfPresent([String: DailyResult].self, forKey: .daily) ?? [:]
        events = try container.decodeIfPresent([String: DailyResult].self, forKey: .events) ?? [:]
        treasures = try container.decodeIfPresent([String: Bool].self, forKey: .treasures) ?? [:]
        twists = try container.decodeIfPresent([String: Bool].self, forKey: .twists) ?? [:]
        missions = try container.decodeIfPresent([String: MissionDay].self,
                                                 forKey: .missions) ?? [:]
        missionRewardDays = try container.decodeIfPresent(Set<String>.self,
                                                          forKey: .missionRewardDays) ?? []
    }

    static func key(day: String, kind: GameKind) -> String {
        "\(day)|\(kind.rawValue)"
    }

    func dailyResult(day: String, kind: GameKind) -> DailyResult? {
        daily[Self.key(day: day, kind: kind)]
    }

    mutating func recordDaily(day: String, kind: GameKind, result: DailyResult) {
        daily[Self.key(day: day, kind: kind)] = result
    }

    func eventResult(day: String) -> DailyResult? {
        events[day]
    }

    mutating func recordEvent(day: String, result: DailyResult) {
        events[day] = result
    }

    // MARK: 보물·변형·임무

    static func treasureKey(day: String, kind: GameKind) -> String {
        "\(day)|\(kind.rawValue)"
    }

    func treasureCount(on day: String) -> Int {
        treasures.keys.filter { $0.hasPrefix("\(day)|") }.count
    }

    mutating func recordTreasure(day: String, kind: GameKind) {
        treasures[Self.treasureKey(day: day, kind: kind)] = true
    }

    mutating func recordTwist(day: String) {
        twists[day] = true
    }

    func missionDay(_ day: String) -> MissionDay {
        missions[day] ?? MissionDay()
    }

    mutating func setMissionDay(_ value: MissionDay, for day: String) {
        missions[day] = value
    }

    func dailyStars(on day: String) -> Int {
        let base = GameKind.allCases.reduce(0) { total, kind in
            total + (dailyResult(day: day, kind: kind)?.stars ?? 0)
        } + (eventResult(day: day)?.stars ?? 0)
        let treasure = treasureCount(on: day)
        let twist = twists[day] == true ? 1 : 0
        let mission = missionRewardDays.contains(day) ? 1 : 0
        return base + treasure + twist + mission
    }

    func summary(on day: String) -> DailyDaySummary {
        let results = GameKind.allCases.compactMap { dailyResult(day: day, kind: $0) }
        let event = eventResult(day: day)
        return DailyDaySummary(
            day: day,
            played: results.count,
            wins: results.filter { $0.outcome == .won }.count,
            failed: results.filter { $0.outcome != .won }.count,
            abandoned: results.filter { $0.outcome == .abandoned }.count,
            stars: dailyStars(on: day),
            eventPlayed: event != nil,
            eventWon: event?.outcome == .won,
            eventFailed: event != nil && event?.outcome != .won)
    }

    var totalStars: Int {
        daily.values.reduce(0) { $0 + $1.stars }
            + events.values.reduce(0) { $0 + $1.stars }
            + treasures.count
            + twists.count
            + missionRewardDays.count
    }

    var dailyResultsCount: Int { daily.count }
    var dailyWinsCount: Int { daily.values.filter { $0.outcome == .won }.count }
    var eventResultsCount: Int { events.count }
    var eventBadgeCount: Int { events.values.filter { $0.stars >= 2 }.count }

    func currentStreak(kind: GameKind, endingOn day: String,
                       calendar: Calendar = .current) -> Int {
        var count = 0
        var cursor = day
        // 비정상적으로 긴 파일도 무한 루프에 빠지지 않게 상한을 둔다.
        while dailyResult(day: cursor, kind: kind) != nil && count < 3_660 {
            count += 1
            cursor = DailyClock.offset(cursor, by: -1, calendar: calendar)
        }
        return count
    }

    func bestStreak(kind: GameKind, calendar: Calendar = .current) -> Int {
        let days = daily.keys.compactMap { key -> String? in
            let parts = key.split(separator: "|")
            guard parts.count == 2, parts[1] == kind.rawValue else { return nil }
            return String(parts[0])
        }.sorted()

        var best = 0
        var run = 0
        var previous: String?
        for day in days {
            if let previous, DailyClock.offset(previous, by: 1, calendar: calendar) == day {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }

    func bestStreakAny(calendar: Calendar = .current) -> Int {
        GameKind.allCases.map { bestStreak(kind: $0, calendar: calendar) }.max() ?? 0
    }

    /// 오늘 아직 안 했어도 어제까지 이어진 연속일수는 살아 있는 것으로 본다.
    func displayStreak(kind: GameKind, today: String,
                       calendar: Calendar = .current) -> Int {
        let current = currentStreak(kind: kind, endingOn: today, calendar: calendar)
        if current > 0 { return current }
        let yesterday = DailyClock.offset(today, by: -1, calendar: calendar)
        return currentStreak(kind: kind, endingOn: yesterday, calendar: calendar)
    }

    func recent(kind: GameKind, days: Int, endingOn day: String,
                calendar: Calendar = .current) -> [(day: String, result: DailyResult?)] {
        DailyClock.recentDays(endingOn: day, count: days, calendar: calendar).map {
            ($0, dailyResult(day: $0, kind: kind))
        }
    }
}

// MARK: - 진행 중인 도전

enum ChallengeMode: String, Codable, Sendable {
    case daily
    case event
    case collection
    case weekly
    case puzzle
    case climb
}

struct ActiveChallenge: Codable, Equatable, Sendable {
    var mode: ChallengeMode
    /// 일일·이벤트는 `yyyy-MM-dd`, 컬렉션은 도전 id(`game.klondike#3`),
    /// 주간은 `yyyy-MM-dd#단계`, 퍼즐은 `puzzle.klondike#0`.
    var id: String
    var gameKind: GameKind
    var ranked: Bool
}

struct ChallengeSummary: Equatable, Sendable {
    let mode: ChallengeMode
    /// 일일·이벤트는 날짜, 컬렉션·퍼즐은 도전 id, 주간은 `주#단계`.
    let id: String
    let kind: GameKind
    let title: String
    let labelKey: String
    let goals: [DailyGoal]
    let result: DailyResult
    let ranked: Bool
    /// 결과 패널 보너스 표시용. 기본값은 표시하지 않음.
    var treasureCount: Int = 0
    var treasureClaimed: Bool = false
    var twist: DailyTwist? = nil
    var twistMet: Bool = false
    /// 주간 원정대 결과 표시용. 0이면 주간 도전이 아니다.
    var weeklyStage: Int = 0
    var weeklyTotal: Int = 0
    var weeklyCompleted: Bool = false
    var weeklyFailed: Bool = false
    var weeklyChestStars: Int = 0
    /// 퍼즐 기준 이동 수. 0이면 퍼즐이 아니다.
    var puzzlePar: Int = 0
    /// 무한 등반 결과 표시용. nil이면 등반이 아니다.
    var climbSummary: ClimbSummary? = nil
    /// 승리 후 결과 패널에서 고를 유물 3개.
    var climbOffer: [ClimbRelic] = []
}

struct ActiveChallengeInfo: Equatable, Sendable {
    let mode: ChallengeMode
    let title: String
    let labelKey: String
    let goals: [DailyGoal]
    let ranked: Bool
    let difficultyTier: Int
    /// 일일 도전에만 붙는 오늘의 변형.
    var twist: DailyTwist? = nil
    /// 무한 등반 진행 정보. nil이면 등반이 아니다.
    var climb: ClimbRun? = nil
}

/// 보드 상단의 '지금 하는 모험' 칩 요약. 일시정지한 등반도 포함한다.
struct ActivePlayInfo: Equatable, Sendable {
    let mode: ChallengeMode
    /// 전체 이름. 칩 도움말·접근성에 쓴다.
    let title: String
    /// 칩에 표시하는 짧은 이름.
    let chipTitle: String
    /// 일시정지한 등반. 누르면 단계를 다시 배분해 이어한다.
    let paused: Bool
}
