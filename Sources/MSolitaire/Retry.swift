// Retry.swift — 도전했지만 해결하지 못한 항목을 한곳에 모은다.
//
// "시작도 안 한 도전"은 결과 키가 없으므로 자연스럽게 빠진다. 일일·이벤트는
// 하루 1회 순위전이라 이미 기록이 있으면 연습 재도전만 가능하고, 컬렉션·퍼즐은
// 최고 기록을 갱신할 수 있다.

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

    var statusKey: String {
        status == .failed ? "retry.status.failed" : "retry.status.partial"
    }
}

// MARK: - 목록 만들기

enum RetryCatalog {
    static func items(daily: DailyState,
                      collections: CollectionState,
                      puzzles: PuzzleState,
                      weeklyRun: WeeklyRun?,
                      weekStart: String,
                      today: String,
                      windowStart: String) -> [RetryItem] {
        var items: [RetryItem] = []
        items.append(contentsOf: dailyItems(daily: daily, today: today,
                                            windowStart: windowStart))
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
        }
    }

    private static func group(for mode: ChallengeMode, day: String?,
                              today: String, expired: Bool) -> RetryGroup {
        if expired { return .expired }
        if mode == .daily || mode == .event {
            return day == today ? .todayPractice : .pastPractice
        }
        return .ready
    }

    /// 이긴 판이라도 목표 3개를 다 채우지 못했으면 "부분 달성"으로 남긴다.
    private static func needsRetry(_ result: DailyResult, goalCount: Int) -> Bool {
        result.outcome != .won || result.stars < goalCount
    }

    // MARK: 일일·이벤트

    private static func dailyItems(daily: DailyState, today: String,
                                   windowStart: String) -> [RetryItem] {
        var items: [RetryItem] = []

        for (key, result) in daily.daily {
            let parts = key.split(separator: "|", maxSplits: 1)
            guard parts.count == 2,
                  let kind = GameKind(rawValue: String(parts[1])) else { continue }
            let day = String(parts[0])
            guard day <= today else { continue }
            let challenge = DailyChallenge.make(day: day, kind: kind)
            guard needsRetry(result, goalCount: challenge.goals.count) else { continue }

            let expired = day < windowStart
            let status: RetryStatus = result.outcome == .won ? .partial : .failed
            items.append(RetryItem(
                id: "daily|\(key)",
                mode: .daily,
                challengeID: key,
                day: day,
                kind: kind,
                title: L(kind.titleKey),
                context: "\(L("retry.context.daily")) · \(DailyClock.display(day: day))",
                goals: challenge.goals,
                met: result.met,
                stars: result.stars,
                status: status,
                expired: expired,
                action: expired ? .expired : .practice,
                group: group(for: .daily, day: day, today: today, expired: expired),
                sortDay: day))
        }

        for (day, result) in daily.events {
            guard day <= today else { continue }
            let event = DailyEvent.make(day: day)
            guard needsRetry(result, goalCount: event.goals.count) else { continue }

            let expired = day < windowStart
            let status: RetryStatus = result.outcome == .won ? .partial : .failed
            items.append(RetryItem(
                id: "event|\(day)",
                mode: .event,
                challengeID: day,
                day: day,
                kind: event.kind,
                title: L(event.titleKey),
                context: "\(L("retry.context.event")) · \(DailyClock.display(day: day))",
                goals: event.goals,
                met: result.met,
                stars: result.stars,
                status: status,
                expired: expired,
                action: expired ? .expired : .practice,
                group: group(for: .event, day: day, today: today, expired: expired),
                sortDay: day))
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
