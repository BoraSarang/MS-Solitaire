// DailyView.swift — 오늘의 도전 5판·오늘의 이벤트·최근 7일 기록.

import SwiftUI
import MSolitaireKit

struct DailyView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss
    /// `ImageRenderer`는 `ScrollView` 내용을 그리지 못한다. 참고 PNG에서는 스크롤 없이 그린다.
    @Environment(\.snapshotRender) private var snapshotRender

    private let gold = Color(hex: "#B8860B")

    /// 달력에서 고른 날짜. 범위(두 달 전 1일~오늘)를 벗어나면 화면에 들어올 때 오늘로 맞춘다.
    /// 시작 날짜는 `controller.dailyLandingDay`가 정한다(명시한 날짜 → 결과 복귀 → 진행 중 도전 → 오늘).
    @State private var selectedDay: String
    @State private var showCalendar = false
    /// 오늘 목록에서 실패한 게임만 남긴다.
    @State private var failedOnly = false

    init(controller: GameController, initialDay: String? = nil) {
        _controller = ObservedObject(wrappedValue: controller)
        _selectedDay = State(initialValue: controller.dailyLandingDay(requested: initialDay))
    }

    private var day: String { selectedDay }
    private var event: DailyEvent { DailyEvent.make(day: day) }
    private var isToday: Bool { day == controller.today }
    private var summary: DailyDaySummary { controller.dailySummary(on: day) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if snapshotRender {
                content
            } else {
                ScrollView(.vertical) {
                    content
                }
                .scrollIndicators(.automatic)
            }
        }
        .frame(width: 760, height: snapshotRender ? 720 : Metrics.sheetHeight(720))
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if !controller.canPlayDaily(day: selectedDay) {
                selectedDay = controller.today
            }
            controller.dailyReturnDay = nil
        }
    }

    /// 시트 본문. 창이 작으면 스크롤되고, 스냅숏에서는 그대로 한 장에 담긴다.
    /// 임무 카드가 있는 날에도 게임 7개가 720pt 안에 들어오도록 행 간격을 압축한다.
    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            eventCard
            if isToday { missionCard }
            HStack(alignment: .firstTextBaseline) {
                Text(L("daily.games").uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Text(L("daily.history.label"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .help(L("daily.history.legend"))
                historyLegendDot(gold, "daily.legend.win")
                historyLegendDot(Palette.danger, "daily.legend.loss")
                historyLegendDot(Color.secondary.opacity(0.35),
                                 "daily.legend.none")
                Spacer()
                Text(L("daily.attempts.note"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                failedOnlyToggle
            }
            VStack(spacing: 6) {
                ForEach(visibleKinds, id: \.self) { kind in
                    gameRow(kind)
                }
                if visibleKinds.isEmpty {
                    Text(L("daily.filter.empty"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(L("daily.range.note"))
                Text(L("daily.practice.note"))
                Text(L("daily.extras.note"))
            }
            .font(.system(size: 9))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 22)
        .padding(.top, 2)
        .padding(.bottom, 14)
    }

    // MARK: 머리말

    /// 제목·별/연속/닫기 한 줄, 날짜 이동·변형 한 줄, 상태 막대 한 줄.
    /// 날짜 줄이 폭을 다 쓰므로 좁은 시트에서도 날짜·변형 칩이 잘리지 않는다.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                Text(L("daily.title"))
                    .font(.system(size: 20, weight: .bold))

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(gold)
                    Text("\(controller.dailyStars(on: day))/\(controller.dailyStarsPossible)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    Text(L(isToday ? "daily.stars.today" : "daily.stars.date"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(gold.opacity(0.12)))
                .fixedSize(horizontal: true, vertical: false)

                if controller.dailyStreak > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                        Text(LF("daily.streak", controller.dailyStreak))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Capsule().fill(Color.orange.opacity(0.10)))
                    .fixedSize(horizontal: true, vertical: false)
                }

                Button {
                    dismiss()
                } label: {
                    Text(L("action.close"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.secondary.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }

            HStack(spacing: 6) {
                dayStepButton(system: "chevron.left",
                              enabled: controller.canPlayDaily(
                                day: DailyClock.offset(day, by: -1))) {
                    selectedDay = DailyClock.offset(day, by: -1)
                }

                Button {
                    showCalendar = true
                } label: {
                    HStack(spacing: 5) {
                        Text(DailyClock.display(day: day))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Image(systemName: "calendar")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.secondary.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .layoutPriority(1)
                .help(L("daily.calendar.title"))
                .popover(isPresented: $showCalendar, arrowEdge: .bottom) {
                    DailyCalendarView(controller: controller,
                                      selectedDay: $selectedDay,
                                      isPresented: $showCalendar)
                }

                dayStepButton(system: "chevron.right",
                              enabled: controller.canPlayDaily(
                                day: DailyClock.offset(day, by: 1))) {
                    selectedDay = DailyClock.offset(day, by: 1)
                }

                if !isToday {
                    Button {
                        selectedDay = controller.today
                    } label: {
                        Text(L("daily.today"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.chromeLine)
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(Capsule().fill(Palette.chromeLine.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }

                passChip
                twistChip

                Spacer(minLength: 0)
            }

            gameStatusBar
                .opacity(summary.status == .none ? 0 : 1)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func dayStepButton(system: String, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.35))
                .frame(width: 18, height: 20)
                .background(Circle().fill(Color.secondary.opacity(enabled ? 0.10 : 0.04)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    /// 그날의 일일 도전에 붙는 변형. 과거 날짜에도 그날의 변형이 그대로 보인다.
    private var twistChip: some View {
        let twist = DailyTwist.make(day: day)
        return HStack(spacing: 4) {
            Image(systemName: twist.icon)
                .font(.system(size: 9, weight: .bold))
            Text(LF("daily.twist.chip", L(twist.titleKey)))
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(gold)
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background(Capsule().fill(gold.opacity(0.12)))
        .help(L(twist.detailKey))
    }

    private var passChip: some View {
        let text: String
        let color: Color
        switch summary.status {
        case .none:
            text = L("daily.pass.none"); color = .secondary
        case .failed:
            text = LF("daily.pass.failedCount", summary.failed); color = Palette.danger
        case .partial:
            text = summary.failed > 0
                ? LF("daily.pass.partialFailed", summary.wins, summary.failed)
                : LF("daily.pass.partial", summary.wins)
            color = gold
        case .cleared:
            text = L("daily.pass.cleared"); color = Color(hex: "#2E7D4F")
        }
        return Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Capsule().fill(color.opacity(0.11)))
    }

    /// 게임 5개를 막대로 요약한다. 오늘 어디가 성공·부분·실패인지 한눈에 보인다.
    private var gameStatusBar: some View {
        HStack(spacing: 3) {
            ForEach(GameKind.allCases, id: \.self) { kind in
                let result = controller.dailyState.dailyResult(day: day, kind: kind)
                let active = controller.isActiveDaily(kind: kind, day: day)
                RoundedRectangle(cornerRadius: 2)
                    .fill(statusFill(result, active: active))
                    .frame(width: 32, height: 5)
                    .help(statusHelp(kind: kind, result: result))
            }

            let eventResult = controller.dailyState.eventResult(day: day)
            Circle()
                .fill(statusFill(eventResult,
                                 active: controller.isActiveEvent(day: day)))
                .frame(width: 6, height: 6)
                .padding(.leading, 1)
                .help(statusHelp(kind: nil, result: eventResult))
        }
    }

    private func statusFill(_ result: DailyResult?, active: Bool) -> Color {
        if active { return Palette.chromeLine }
        guard let result else { return Color.secondary.opacity(0.16) }
        switch result.outcome {
        case .won:
            return result.fullyMet ? Color(hex: "#2E7D4F") : gold
        case .lost:
            return Palette.danger
        case .abandoned:
            return Color.secondary.opacity(0.45)
        }
    }

    private func statusHelp(kind: GameKind?, result: DailyResult?) -> String {
        let name = kind.map { L($0.titleKey) } ?? L("event.label")
        guard let result else { return "\(name) · \(L("daily.result.none"))" }
        return "\(name) · \(L(outcomeKey(result.outcome)))"
    }

    private func outcomeKey(_ outcome: DailyOutcome) -> String {
        switch outcome {
        case .won: return "daily.result.won"
        case .lost: return "daily.result.lost"
        case .abandoned: return "daily.result.abandoned"
        }
    }

    private var visibleKinds: [GameKind] {
        guard failedOnly else { return GameKind.allCases }
        return GameKind.allCases.filter {
            guard let result = controller.dailyState.dailyResult(day: day, kind: $0) else {
                return false
            }
            return result.outcome != .won
        }
    }

    private var failedOnlyToggle: some View {
        Button {
            failedOnly.toggle()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: failedOnly
                      ? "line.3.horizontal.decrease.circle.fill"
                      : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 9, weight: .semibold))
                Text(L("daily.filter.failedOnly"))
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(failedOnly ? Palette.danger : Color.secondary)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(Capsule().fill((failedOnly ? Palette.danger : Color.secondary)
                .opacity(0.10)))
        }
        .buttonStyle(.plain)
        .help(L("daily.filter.failedOnly.help"))
    }

    // MARK: 오늘의 이벤트

    private var eventCard: some View {
        let result = controller.dailyState.eventResult(day: day)
        let met = result?.met ?? [false, false, false]

        return HStack(alignment: .top, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "#D9A33A"), Color(hex: "#8C5A12")],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(L(event.titleKey))
                        .font(.system(size: 16, weight: .bold))
                    DifficultyBadge(tier: event.difficultyTier)
                    Text(L(event.kind.titleKey))
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .frame(height: 17)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        .foregroundStyle(.secondary)
                    if result != nil {
                        statusChip(result)
                    }
                }

                Text(L(event.ruleKey))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach(Array(event.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < met.count && met[index])
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 7) {
                stars(result?.stars ?? 0)
                Text(L("event.badge"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                playButton(title: result == nil ? L("action.play") : L("action.practice"),
                           tint: Color(hex: "#8C5A12"), ink: .white) {
                    controller.startEvent(day: day)
                }
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [gold.opacity(0.14), gold.opacity(0.04)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(gold.opacity(0.35), lineWidth: 1)
                )
        )
    }

    // MARK: 오늘의 임무

    /// 오늘만 계산하는 행동 목표 3개. 별 보상은 하루 1개.
    private var missionCard: some View {
        let plan = controller.todayMissionPlan
        let claimed = controller.missionRewardClaimed
        let doneCount = plan.missions.filter {
            controller.missionProgress($0.kind) >= $0.target
        }.count

        return HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "#4E7A5A"), Color(hex: "#24402C")],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "checklist")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(L("mission.title"))
                        .font(.system(size: 15, weight: .bold))
                    Text(L("mission.note"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    if claimed {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 8))
                            Text(L("mission.claimed"))
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(gold)
                    } else {
                        Text("\(doneCount)/\(plan.missions.count)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    ForEach(plan.missions) { mission in
                        missionTile(mission)
                    }
                }
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [Color(hex: "#2E7D4F").opacity(0.13),
                                              Color(hex: "#2E7D4F").opacity(0.04)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(hex: "#2E7D4F").opacity(0.32), lineWidth: 1)
                )
        )
    }

    private func missionTile(_ mission: Mission) -> some View {
        let progress = min(controller.missionProgress(mission.kind), mission.target)
        let done = progress >= mission.target
        let ratio = mission.target > 0
            ? min(1, Double(progress) / Double(mission.target)) : 1
        let barWidth: CGFloat = 64

        return HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill((done ? gold : Color.secondary).opacity(0.13))
                Image(systemName: done ? "checkmark" : mission.kind.icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(done ? gold : Color.secondary)
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(L(mission.kind.titleKey))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(done ? gold : Color.primary)
                    .lineLimit(1)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.15))
                        .frame(width: barWidth, height: 3)
                    Capsule()
                        .fill(done ? gold : Palette.chromeLine)
                        .frame(width: barWidth * ratio, height: 3)
                }
            }

            Spacer(minLength: 2)

            Text("\(progress)/\(mission.target)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(done ? gold : Color.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(done ? gold.opacity(0.55) : Color.secondary.opacity(0.16),
                                lineWidth: 1)
                )
        )
        .help(L(mission.kind.detailKey))
    }

    // MARK: 게임별 도전

    private func gameRow(_ kind: GameKind) -> some View {
        let challenge = controller.dailyChallenge(kind: kind, day: day)
        let result = controller.dailyState.dailyResult(day: day, kind: kind)
        let met = result?.met ?? [false, false, false]
        let streak = controller.dailyState.displayStreak(kind: kind, today: controller.today)
        let active = controller.isActiveDaily(kind: kind, day: day)

        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(L(kind.titleKey))
                        .font(.system(size: 13, weight: .semibold))
                    DifficultyBadge(tier: challenge.difficultyTier, compact: true)
                    Text(L(kind.subtitleKey))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    if active {
                        Text(L("daily.inprogress"))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.chromeLine)
                    }
                    if streak > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 8))
                            Text(LF("daily.streak.short", streak))
                                .font(.system(size: 9, weight: .medium))
                        }
                        .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Array(challenge.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < met.count && met[index])
                    }
                    treasureRowChip(kind)
                }
            }

            Spacer(minLength: 6)

            miniCalendar(kind: kind)

            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    if let result {
                        statusChip(result)
                    } else {
                        Text(L("daily.result.none"))
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    stars(result?.stars ?? 0)
                }
                playButton(title: result == nil ? L("action.play")
                                                : L("daily.action.practiceAgain"),
                           tint: Palette.chromeLine, ink: Palette.darkInk) {
                    controller.startDaily(kind: kind, day: day)
                }
                .help(result == nil ? L("daily.action.startHelp")
                                    : L("daily.practice.lockedHelp"))
            }
            .frame(width: 148, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(active ? Palette.chromeLine.opacity(0.6)
                                       : Color.secondary.opacity(0.16),
                                lineWidth: active ? 1.5 : 1)
                )
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(statusFill(result, active: active))
                .frame(width: 3)
                .padding(.vertical, 9)
                .padding(.leading, 2)
                .opacity(result == nil && !active ? 0 : 1)
        }
    }

    // MARK: 조각

    /// 그날·그 게임의 보물 3장. 획득 전에는 카드 이름, 획득 뒤에는 체크로 바뀐다.
    private func treasureRowChip(_ kind: GameKind) -> some View {
        let hunt = TreasureHunt.make(day: day, kind: kind,
                                     options: controller.dailyChallenge(kind: kind,
                                                                        day: day).options)
        let claimed = controller.dailyState.treasures[
            DailyState.treasureKey(day: day, kind: kind)] == true
        let text = claimed
            ? LF("treasure.claimed", TreasureHunt.count)
            : hunt.keys.map(\.description).joined(separator: " ")
        return HStack(spacing: 4) {
            Image(systemName: claimed ? "checkmark.seal.fill" : "diamond")
                .font(.system(size: 8, weight: .semibold))
            Text(text)
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(claimed ? gold : Color.secondary)
        .padding(.horizontal, 7)
        .frame(height: 19)
        .background(Capsule().fill((claimed ? gold : Color.secondary).opacity(0.10)))
        .help(L("treasure.help"))
    }

    private func goalChip(_ goal: DailyGoal, met: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: met ? "star.fill" : "star")
                .font(.system(size: 8, weight: .semibold))
            Text(goal.shortLabel)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(met ? gold : Color.secondary)
        .padding(.horizontal, 7)
        .frame(height: 19)
        .background(Capsule().fill(met ? gold.opacity(0.14) : Color.secondary.opacity(0.08)))
    }

    private func stars(_ count: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < count ? "star.fill" : "star")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(index < count ? gold : Color.secondary.opacity(0.35))
            }
        }
    }

    private func statusChip(_ result: DailyResult?) -> some View {
        let text: String
        let color: Color
        switch result?.outcome {
        case .won:
            text = L("daily.result.won"); color = Color(hex: "#2E7D4F")
        case .lost:
            text = L("daily.result.lost"); color = Palette.danger
        case .abandoned:
            text = L("daily.result.abandoned"); color = .secondary
        case nil:
            text = L("daily.result.none"); color = .secondary
        }
        return Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(Capsule().fill(color.opacity(0.10)))
    }

    private func playButton(title: String, tint: Color, ink: Color,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ink)
                .padding(.horizontal, 12)
                .frame(height: 24)
                .background(Capsule().fill(tint.opacity(0.95)))
        }
        .buttonStyle(.plain)
    }

    private func miniCalendar(kind: GameKind) -> some View {
        let days = controller.dailyState.recent(kind: kind, days: 7,
                                                endingOn: day)
        return HStack(spacing: 3) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, entry in
                RoundedRectangle(cornerRadius: 2)
                    .fill(dayColor(entry.result))
                    .frame(width: 9, height: 18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.secondary.opacity(0.22), lineWidth: 0.5)
                    )
                    .help("\(entry.day) · \(entry.result?.stars ?? 0)")
            }
        }
    }

    /// 행 막대(최근 7일) 범례.
    private func historyLegendDot(_ color: Color, _ key: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(L(key))
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
        }
    }

    private func dayColor(_ result: DailyResult?) -> Color {
        guard let result else { return Color.secondary.opacity(0.10) }
        if result.outcome == .abandoned { return Color.secondary.opacity(0.45) }
        if result.outcome != .won { return Palette.danger.opacity(0.78) }
        switch result.stars {
        case 3: return gold
        case 2: return gold.opacity(0.62)
        case 1: return gold.opacity(0.34)
        default: return Color.secondary.opacity(0.32)
        }
    }
}

// MARK: - 날짜 선택 달력

/// 두 달 전 1일부터 오늘까지 고를 수 있는 작은 달력.
/// 날짜마다 승리 진행을 점으로 표시하고, 고르면 그 날짜의 도전 목록으로 돌아간다.
struct DailyCalendarView: View {
    @ObservedObject var controller: GameController
    @Binding var selectedDay: String
    @Binding var isPresented: Bool

    @State private var month: String

    private let gold = Color(hex: "#B8860B")

    init(controller: GameController, selectedDay: Binding<String>,
         isPresented: Binding<Bool>) {
        self.controller = controller
        _selectedDay = selectedDay
        _isPresented = isPresented
        _month = State(initialValue: DailyClock.startOfMonth(selectedDay.wrappedValue))
    }

    private var earliestMonth: String {
        DailyClock.startOfMonth(controller.dailyWindowStart)
    }

    private var latestMonth: String {
        DailyClock.startOfMonth(controller.today)
    }

    private var days: [String] { DailyClock.days(inMonthOf: month) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                monthButton(system: "chevron.left", delta: -1)

                Text(DailyClock.monthDisplay(month))
                    .font(.system(size: 13, weight: .semibold))
                    .frame(minWidth: 108)

                monthButton(system: "chevron.right", delta: 1)

                Spacer(minLength: 4)

                Button {
                    selectedDay = controller.today
                    month = DailyClock.startOfMonth(controller.today)
                    isPresented = false
                } label: {
                    Text(L("daily.today"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.chromeLine)
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(Capsule().fill(Palette.chromeLine.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 0) {
                ForEach(DailyClock.weekdaySymbols(), id: \.self) { symbol in
                    Text(symbol)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3),
                                     count: 7),
                      spacing: 3) {
                ForEach(0..<DailyClock.weekdayIndex(days.first ?? month), id: \.self) { _ in
                    Color.clear.frame(height: 32)
                }
                ForEach(days, id: \.self) { day in
                    dayCell(day)
                }
            }

            Divider()

            let summary = controller.dailySummary(on: selectedDay)
            VStack(spacing: 5) {
                HStack(spacing: 10) {
                    legendDot(color: gold, label: L("daily.legend.win"))
                    legendDot(color: Palette.danger, label: L("daily.legend.loss"))
                    legendDot(color: Color.secondary.opacity(0.35),
                              label: L("daily.legend.none"))
                    Spacer(minLength: 2)
                }
                HStack(spacing: 6) {
                    Text(L("daily.legend.fill"))
                    Spacer(minLength: 2)
                    Text(LF("daily.calendar.summary", summary.wins,
                            summary.failed, summary.stars))
                        .monospacedDigit()
                }
            }
            .font(.system(size: 8))
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 326)
    }

    private func monthButton(system: String, delta: Int) -> some View {
        let target = DailyClock.addMonths(month, by: delta)
        let enabled = target >= earliestMonth && target <= latestMonth
        return Button {
            month = target
        } label: {
            Image(systemName: system)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.35))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.secondary.opacity(enabled ? 0.10 : 0.04)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func dayCell(_ day: String) -> some View {
        let summary = controller.dailySummary(on: day)
        let enabled = controller.canPlayDaily(day: day)
        let selected = day == selectedDay
        let today = day == controller.today

        return Button {
            guard enabled else { return }
            selectedDay = day
            isPresented = false
        } label: {
            VStack(spacing: 3) {
                Text("\(DailyClock.dayOfMonth(day))")
                    .font(.system(size: 11,
                                  weight: today || selected ? .bold : .regular,
                                  design: .rounded))
                    .foregroundStyle(textColor(enabled: enabled, selected: selected))
                dayPips(day: day, enabled: enabled, summary: summary)
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(dayBackground(summary, selected: selected, enabled: enabled))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(today && !selected ? Palette.chromeLine.opacity(0.55)
                                              : Color.clear,
                            lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(helpText(day, summary: summary, enabled: enabled))
    }

    /// 게임 5개의 결과를 점 5개로 보여 준다. 금색=승리, 빨강=실패, 회색=미도전.
    private func dayPips(day: String, enabled: Bool,
                         summary: DailyDaySummary) -> some View {
        HStack(spacing: 2) {
            ForEach(GameKind.allCases, id: \.self) { kind in
                let result = controller.dailyState.dailyResult(day: day, kind: kind)
                Circle()
                    .fill(pipColor(result))
                    .frame(width: 3, height: 3)
                    .help(pipHelp(kind: kind, result: result))
            }
            if summary.eventPlayed {
                Image(systemName: "sparkle")
                    .font(.system(size: 5, weight: .bold))
                    .foregroundStyle(summary.eventWon ? gold : Palette.danger)
                    .help(L("event.label"))
            }
        }
        .opacity(enabled ? 1 : 0)
    }

    private func pipColor(_ result: DailyResult?) -> Color {
        guard let result else { return Color.secondary.opacity(0.18) }
        switch result.outcome {
        case .won: return result.fullyMet ? gold : gold.opacity(0.48)
        case .lost: return Palette.danger
        case .abandoned: return Color.secondary.opacity(0.55)
        }
    }

    private func pipHelp(kind: GameKind, result: DailyResult?) -> String {
        guard let result else { return "\(L(kind.titleKey)) · \(L("daily.result.none"))" }
        let key: String
        switch result.outcome {
        case .won: key = "daily.result.won"
        case .lost: key = "daily.result.lost"
        case .abandoned: key = "daily.result.abandoned"
        }
        return "\(L(kind.titleKey)) · \(L(key)) · \(result.stars)/3"
    }

    /// 완료한 날은 금색, 전부 실패한 날은 옅은 빨강으로 칠한다.
    private func dayBackground(_ summary: DailyDaySummary, selected: Bool,
                               enabled: Bool) -> Color {
        if selected { return Palette.chromeLine.opacity(0.85) }
        guard enabled else { return .clear }
        if summary.status == .cleared { return gold.opacity(0.16) }
        if summary.played == GameKind.allCases.count,
           summary.failed == summary.played {
            return Palette.danger.opacity(0.11)
        }
        if summary.status == .failed { return Palette.danger.opacity(0.07) }
        return .clear
    }

    private func textColor(enabled: Bool, selected: Bool) -> Color {
        if selected { return Palette.darkInk }
        return enabled ? .primary : Color.secondary.opacity(0.32)
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(label)
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
        }
    }

    private func helpText(_ day: String, summary: DailyDaySummary,
                          enabled: Bool) -> String {
        guard enabled else { return L("daily.pass.locked") }
        return LF("daily.calendar.dayHelp", DailyClock.display(day: day),
                  summary.wins, summary.failed, summary.stars)
    }
}
