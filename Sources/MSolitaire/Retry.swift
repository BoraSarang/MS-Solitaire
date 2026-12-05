// Retry.swift — 도전했지만 해결하지 못한 항목을 한곳에 모은다.
//
// "시작도 안 한 도전"은 결과 키가 없으므로 자연스럽게 빠진다. 일일·이벤트는
// 하루 1회 순위전이라 기록이 확정되면 바꿀 수 없다. 그래서 목록에는 오늘 연습만
// 남기고 미해결 수에 세지 않는다. 컬렉션·퍼즐·주간은 다시 도전해 기록을 바꿀 수
// 있으므로 해결하면 목록에서 사라진다.

import Foundation
import MSolitaireKit

// MARK: - 분류

enum RetryStatus: String, Equatable, Sendable {
    /// 도전했지만 이기지 못했다.
    case failed
    /// 이겼지만 목표·별을 모두 채우지 못했다.
    case partial
}

enum RetryAction: Equatable, Sendable {
    /// 일일·이벤트: 같은 판을 연습으로 다시.
    case practice
    /// 컬렉션·퍼즐: 최고 기록 갱신.
    case retry
    /// 주간 원정대: 1단계부터 다시.
    case weeklyRestart
    /// 재도전 기간이 지났다.
    case expired
}

/// 재도전 목록의 묶음. 실행 가능성 순서대로 보여 준다.
enum RetryGroup: String, CaseIterable, Identifiable, Sendable {
    case ready
    case todayPractice
    case pastPractice
    case expired

    var id: String { rawValue }

    var titleKey: String { "retry.group.\(rawValue)" }
}

struct RetryItem: Identifiable, Equatable, Sendable {
    let id: String
    let mode: ChallengeMode
    /// 다시 시작할 때 쓰는 도전 id(일일은 날짜, 컬렉션·퍼즐은 도전 id).
    let challengeID: String
    let day: String?
    let kind: GameKind
    let title: String
    let context: String
    let goals: [DailyGoal]
    let met: [Bool]
    let stars: Int
    let status: RetryStatus
    let expired: Bool
    let action: RetryAction
    let group: RetryGroup
    let sortDay: String

    var isActionable: Bool { action != .expired }

    /// 순위전 기록이 확정되어 연습만 가능한 항목. 미해결 수에 세지 않는다.
    var isPracticeOnly: Bool { action == .practice }

    var statusKey: String {
        status == .failed ? "retry.status.failed" : "retry.status.partial"
    }
}

// MARK: - 화면 집계
//
// 재도전 화면의 모든 숫자는 같은 목록에서 나온다. 항목마다 정확히 한 분류만
// 세므로 상태 칩 합계·모드 칩 합계·목록 행 수가 항상 같다. 예전에는 헤더가
// 연습·만료를 빼고 모드 칩은 전부 세서 같은 화면에서 숫자가 어긋났다.

/// 재도전 항목의 겹치지 않는 분류. 연습·만료가 상태보다 우선한다.
enum RetryBucket: String, CaseIterable, Sendable {
    case failed
    case partial
    case practice
    case expired
}

extension RetryItem {
    var bucket: RetryBucket {
        if expired { return .expired }
        if isPracticeOnly { return .practice }
        return status == .failed ? .failed : .partial
    }
}

enum RetryModeFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case daily
    case collections
    case puzzles
    case weekly

    var id: String { rawValue }
    var titleKey: String { "retry.filter.\(rawValue)" }

    func matches(_ item: RetryItem) -> Bool {
        switch self {
        case .all: return true
        case .daily: return item.mode == .daily || item.mode == .event
        case .collections: return item.mode == .collection
        case .puzzles: return item.mode == .puzzle
        case .weekly: return item.mode == .weekly
        }
    }
}

enum RetryStatusFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case failed
    case partial
    case practice
    case expired

    var id: String { rawValue }
    var titleKey: String { "retry.filter.\(rawValue)" }

    func matches(_ item: RetryItem) -> Bool {
        switch self {
        case .all: return true
        case .failed: return item.bucket == .failed
        case .partial: return item.bucket == .partial
        case .practice: return item.bucket == .practice
        case .expired: return item.bucket == .expired
        }
    }
}

/// 화면에 보이는 숫자의 단일 출처. `count(for:)`는 해당 필터로 걸렀을 때의
/// 행 수와 같고, 모든 분류의 합은 `total`과 같다.
struct RetrySummary: Equatable, Sendable {
    private let buckets: [RetryBucket: Int]
    private let modes: [ChallengeMode: Int]

    init(items: [RetryItem]) {
        var buckets: [RetryBucket: Int] = [:]
        var modes: [ChallengeMode: Int] = [:]
        for item in items {
            buckets[item.bucket, default: 0] += 1
            modes[item.mode, default: 0] += 1
        }
        self.buckets = buckets
        self.modes = modes
    }

    var total: Int { buckets.values.reduce(0, +) }

    func count(_ bucket: RetryBucket) -> Int { buckets[bucket] ?? 0 }

    func count(for filter: RetryModeFilter) -> Int {
        switch filter {
        case .all: return total
        case .daily: return (modes[.daily] ?? 0) + (modes[.event] ?? 0)
        case .collections: return modes[.collection] ?? 0
        case .puzzles: return modes[.puzzle] ?? 0
        case .weekly: return modes[.weekly] ?? 0
        }
    }

    func count(for filter: RetryStatusFilter) -> Int {
        switch filter {
        case .all: return total
        case .failed: return count(.failed)
        case .partial: return count(.partial)
        case .practice: return count(.practice)
        case .expired: return count(.expired)
        }
    }
}

// MARK: - 목록 만들기

enum RetryCatalog {
    static func items(daily: DailyState,
                      collections: CollectionState,
                      puzzles: PuzzleState,
                      weeklyRun: WeeklyRun?,
                      weekStart: String,
                      today: String) -> [RetryItem] {
        var items: [RetryItem] = []
        items.append(contentsOf: dailyItems(daily: daily, today: today))
        items.append(contentsOf: collectionItems(collections))
        items.append(contentsOf: puzzleItems(puzzles))
        if let weekly = weeklyItem(run: weeklyRun, weekStart: weekStart) {
            items.append(weekly)
        }
        return items.sorted(by: order)
    }

    /// 미해결 우선, 그다음 최근 날짜, 그다음 모드 순서.
    private static func order(_ a: RetryItem, _ b: RetryItem) -> Bool {
        if a.group != b.group {
            let lhs = RetryGroup.allCases.firstIndex(of: a.group) ?? 0
            let rhs = RetryGroup.allCases.firstIndex(of: b.group) ?? 0
            return lhs < rhs
        }
        if a.sortDay != b.sortDay { return a.sortDay > b.sortDay }
        if a.mode != b.mode { return modeOrder(a.mode) < modeOrder(b.mode) }
        return a.title < b.title
    }

    private static func modeOrder(_ mode: ChallengeMode) -> Int {
        switch mode {
        case .daily: return 0
        case .event: return 1
        case .collection: return 2
        case .weekly: return 3
        case .puzzle: return 4
        case .climb: return 5
        }
    }

    /// 이긴 판이라도 목표 3개를 다 채우지 못했으면 "부분 달성"으로 남긴다.
    private static func needsRetry(_ result: DailyResult, goalCount: Int) -> Bool {
        result.outcome != .won || result.stars < goalCount
    }

    // MARK: 일일·이벤트

    /// 오늘의 일일·이벤트 중 아직 목표를 다 채우지 못한 것만 연습 항목으로 둔다.
    /// 지난 날짜는 일일 화면에서 연습할 수 있으므로 목록에 쌓지 않는다.
    private static func dailyItems(daily: DailyState, today: String) -> [RetryItem] {
        var items: [RetryItem] = []

        for kind in GameKind.allCases {
            guard let result = daily.dailyResult(day: today, kind: kind) else { continue }
            let challenge = DailyChallenge.make(day: today, kind: kind)
            guard needsRetry(result, goalCount: challenge.goals.count) else { continue }
            items.append(RetryItem(
                id: "daily|\(today)|\(kind.rawValue)",
                mode: .daily,
                challengeID: DailyState.key(day: today, kind: kind),
                day: today,
                kind: kind,
                title: L(kind.titleKey),
                context: "\(L("retry.context.daily")) · \(DailyClock.display(day: today))",
                goals: challenge.goals,
                met: result.met,
                stars: result.stars,
                status: result.outcome == .won ? .partial : .failed,
                expired: false,
                action: .practice,
                group: .todayPractice,
                sortDay: today))
        }

        if let result = daily.eventResult(day: today) {
            let event = DailyEvent.make(day: today)
            if needsRetry(result, goalCount: event.goals.count) {
                items.append(RetryItem(
                    id: "event|\(today)",
                    mode: .event,
                    challengeID: today,
                    day: today,
                    kind: event.kind,
                    title: L(event.titleKey),
                    context: "\(L("retry.context.event")) · \(DailyClock.display(day: today))",
                    goals: event.goals,
                    met: result.met,
                    stars: result.stars,
                    status: result.outcome == .won ? .partial : .failed,
                    expired: false,
                    action: .practice,
                    group: .todayPractice,
                    sortDay: today))
            }
        }

        return items
    }

    // MARK: 컬렉션

    private static func collectionItems(_ collections: CollectionState) -> [RetryItem] {
        var items: [RetryItem] = []

        for collection in CollectionCatalog.all {
            for challenge in collection.challenges {
                guard let result = collections.result(challengeID: challenge.id) else {
                    continue
                }
                guard needsRetry(result, goalCount: challenge.goals.count) else {
                    continue
                }
                items.append(RetryItem(
                    id: "collection|\(challenge.id)",
                    mode: .collection,
                    challengeID: challenge.id,
                    day: nil,
                    kind: challenge.kind,
                    title: L(collection.titleKey),
                    context: "\(L(challenge.kind.titleKey)) · \(LF("collection.challenge", challenge.number))",
                    goals: challenge.goals,
                    met: result.met,
                    stars: result.stars,
                    status: result.outcome == .won ? .partial : .failed,
                    expired: false,
                    action: .retry,
                    group: .ready,
                    sortDay: ""))
            }
        }

        return items
    }

    // MARK: 퍼즐

    private static func puzzleItems(_ puzzles: PuzzleState) -> [RetryItem] {
        var items: [RetryItem] = []

        for puzzle in PuzzleCatalog.all {
            guard let result = puzzles.result(id: puzzle.id) else { continue }
            guard needsRetry(result, goalCount: puzzle.goals.count) else { continue }
            items.append(RetryItem(
                id: "puzzle|\(puzzle.id)",
                mode: .puzzle,
                challengeID: puzzle.id,
                day: nil,
                kind: puzzle.kind,
                title: LF("puzzle.name", L(puzzle.kind.titleKey), puzzle.number),
                context: "\(L("puzzle.title")) · \(LF("puzzle.par", puzzle.parMoves))",
                goals: puzzle.goals,
                met: result.met,
                stars: result.stars,
                status: result.outcome == .won ? .partial : .failed,
                expired: false,
                action: .retry,
                group: .ready,
                sortDay: ""))
        }

        return items
    }

    // MARK: 주간

    private static func weeklyItem(run: WeeklyRun?, weekStart: String) -> RetryItem? {
        guard let run, run.failed, !run.completed else { return nil }
        let plan = WeeklyPlan.make(weekStart: weekStart)
        guard !plan.stages.isEmpty else { return nil }
        let index = min(max(run.stage, 0), plan.stages.count - 1)
        let stage = plan.stages[index]
        let result = run.results[index]
        let title = stage.isBoss
            ? LF("weekly.boss.title", L(stage.kind.titleKey))
            : LF("weekly.stage.title", stage.number, L(stage.kind.titleKey))

        return RetryItem(
            id: "weekly|\(weekStart)",
            mode: .weekly,
            challengeID: WeeklyPlan.stageID(weekStart: weekStart, stage: index),
            day: nil,
            kind: stage.kind,
            title: title,
            context: "\(L("weekly.title")) · \(LF("weekly.stage.chip", stage.number, WeeklyPlan.stageCount))",
            goals: stage.goals,
            met: result?.met ?? [],
            stars: 0,
            status: .failed,
            expired: false,
            action: .weeklyRestart,
            group: .ready,
            sortDay: weekStart)
    }
}
