// JourneyView.swift — 주간 원정대·시즌 트랙·카드 앨범·퍼즐 랩.

import SwiftUI
import MSolitaireKit

struct JourneyView: View {
    @ObservedObject var controller: GameController
    @Binding var tab: JourneyTab
    @Environment(\.dismiss) private var dismiss
    @Environment(\.snapshotRender) private var snapshotRender
    @State private var confirmAbandon = false

    private let gold = Color(hex: "#B8860B")

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            // 재도전은 자체 스크롤을 쓰므로 겹치지 않게 그대로 둔다.
            // 스냅숏(`ImageRenderer`)은 `ScrollView` 내용을 못 그려 스크롤 없이 그린다.
            if tab == .retry || snapshotRender {
                tabContent
            } else {
                ScrollView(.vertical) {
                    tabContent
                }
                .scrollIndicators(.automatic)
            }
        }
        .frame(width: 800, height: sheetHeight)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var tabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch tab {
            case .climb: climbTab
            case .weekly: weeklyTab
            case .season: seasonTab
            case .album: albumTab
            case .puzzles: puzzleTab
            case .retry: retryTab
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 탭마다 내용 높이가 달라 빈 공간이 크게 남지 않도록 시트 높이를 맞춘다.
    /// 창이 작으면 줄이고, 남는 내용은 탭 안에서 스크롤한다.
    private var sheetHeight: CGFloat {
        let ideal: CGFloat
        switch tab {
        case .climb: ideal = 560
        case .weekly: ideal = 580
        case .season: ideal = 620
        case .album: ideal = 610
        case .puzzles: ideal = 720
        case .retry: ideal = snapshotRender ? 780 : 720
        }
        return snapshotRender ? ideal : Metrics.sheetHeight(ideal)
    }

    // MARK: 머리말

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("journey.title"))
                    .font(.system(size: 20, weight: .bold))
                Text(L("journey.subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            HStack(spacing: 4) {
                ForEach(JourneyTab.allCases) { item in
                    tabButton(item)
                }
            }
            .layoutPriority(1)

            HStack(spacing: 5) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(gold)
                Text("\(controller.totalStars)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Text(L("journey.stars.total"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(gold.opacity(0.12)))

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
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    private func tabButton(_ item: JourneyTab) -> some View {
        let selected = tab == item
        return Button {
            tab = item
        } label: {
            HStack(spacing: 4) {
                Image(systemName: item.icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(L(item.titleKey))
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .fixedSize(horizontal: true, vertical: false)
                if item == .retry, controller.retryFailedCount > 0 {
                    Text("\(controller.retryFailedCount)")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .frame(height: 13)
                        .background(Capsule().fill(Palette.danger))
                        .help(LF("retry.badge.help", controller.retryFailedCount))
                }
            }
            .foregroundStyle(selected ? Palette.darkInk : Color.secondary)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                Capsule().fill(selected ? Palette.chromeLine.opacity(0.85)
                                        : Color.secondary.opacity(0.10))
            )
        }
        .buttonStyle(.plain)
        .help(L(item.titleKey))
    }

    // MARK: 재도전

    private var retryTab: some View {
        RetryBoard(controller: controller)
    }

    // MARK: 무한 등반

    private var climbTab: some View {
        let state = controller.climbState
        let run = state.run

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(hex: "#4E7A4A"),
                                                      Color(hex: "#1E3520")],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                    Image(systemName: "figure.stairs")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(L("climb.title"))
                            .font(.system(size: 16, weight: .bold))
                        Text(L("climb.subtitle"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    Text(L("climb.rule"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        recordChip("trophy.fill", LF("climb.best.score", state.record.bestScore))
                        recordChip("figure.stairs", LF("climb.best.lap", state.record.bestLap))
                        recordChip("checkmark.circle.fill", LF("climb.best.wins", state.record.bestWins))
                        recordChip("arrow.triangle.2.circlepath", LF("climb.runs", state.record.totalRuns))
                    }
                }

                Spacer(minLength: 6)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [Color(hex: "#4E7A4A").opacity(0.16),
                                                  Color(hex: "#4E7A4A").opacity(0.04)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(hex: "#4E7A4A").opacity(0.35), lineWidth: 1))
            )

            if let run {
                climbRunCard(run, choosing: state.isChoosingRelic)
            } else {
                HStack(spacing: 10) {
                    Button {
                        controller.startClimb(daily: false)
                    } label: {
                        climbStartLabel("infinity", L("climb.start.free"), L("climb.start.free.note"))
                    }
                    .buttonStyle(.plain)

                    Button {
                        controller.startClimb(daily: true)
                    } label: {
                        climbStartLabel("calendar", L("climb.start.daily"),
                                        LF("climb.start.daily.note", controller.today))
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
            }

            if let run {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text(L("climb.relic.shelf"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(LF("climb.relic.total", run.relics.count))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 6) {
                        ForEach(ClimbRelic.allCases, id: \.self) { relic in
                            relicTag(relic, count: run.relicCount(relic))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }

            Text(L("climb.rule.detail"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .alert(L("climb.abandon.title"), isPresented: $confirmAbandon) {
            Button(L("climb.abandon.confirm"), role: .destructive) {
                controller.abandonClimb()
            }
            Button(L("action.cancel"), role: .cancel) {}
        } message: {
            Text(L("climb.abandon.body"))
        }
    }

    private func recordChip(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
        }
        .foregroundStyle(.secondary)
    }

    private func climbStartLabel(_ icon: String, _ title: String, _ note: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(note)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(Palette.accent.opacity(0.28), lineWidth: 1))
        )
    }

    private func climbRunCard(_ run: ClimbRun, choosing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(LF("climb.stage.chip", run.lap, run.stage + 1))
                    .font(.system(size: 12, weight: .bold))
                Text(L(run.kind.titleKey))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                if choosing {
                    Text(L("climb.status.choosing"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(gold)
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(gold.opacity(0.13)))
                } else if run.paused {
                    Text(L("climb.status.paused"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                } else {
                    Text(L("climb.status.active"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color(hex: "#2E7D4F"))
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(Color(hex: "#2E7D4F").opacity(0.12)))
                }
                Spacer(minLength: 4)
                Text(LF("climb.score", run.score))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
            }

            HStack(spacing: 12) {
                HStack(spacing: 3) {
                    ForEach(0..<max(run.maxLives, run.lives), id: \.self) { index in
                        Image(systemName: index < run.lives ? "heart.fill" : "heart")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(index < run.lives ? Palette.danger
                                                               : Color.secondary.opacity(0.4))
                    }
                }
                budgetChip("arrow.uturn.backward", run.stageUndo, run.undoBudget)
                budgetChip("lightbulb", run.stageHint, run.hintBudget)
                if run.attempt > 0 {
                    Text(LF("climb.attempts", run.attempt))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                if choosing {
                    Button {
                        controller.showJourney = false
                        controller.showWin = true
                    } label: {
                        climbActionLabel(L("climb.choose.relic"), prominent: true)
                    }
                    .buttonStyle(.plain)
                } else if run.paused {
                    Button {
                        controller.resumeClimb()
                    } label: {
                        climbActionLabel(L("climb.resume"), prominent: true)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        controller.pauseClimb()
                        controller.showJourney = true
                        controller.journeyTab = .climb
                    } label: {
                        climbActionLabel(L("climb.pause"), prominent: false)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    confirmAbandon = true
                } label: {
                    climbActionLabel(L("climb.abandon"), prominent: false)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(Palette.accent.opacity(0.22), lineWidth: 1))
        )
    }

    private func budgetChip(_ icon: String, _ value: Int, _ max: Int) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text("\(value)/\(max)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
        }
        .foregroundStyle(value > 0 ? Palette.textPrimary : Color.secondary)
    }

    private func climbActionLabel(_ title: String, prominent: Bool) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(prominent ? Palette.darkInk : Color.secondary)
            .padding(.horizontal, 11)
            .frame(height: 22)
            .background(Capsule().fill(prominent ? Palette.accent.opacity(0.9)
                                                 : Color.secondary.opacity(0.10)))
    }

    private func relicTag(_ relic: ClimbRelic, count: Int) -> some View {
        let maxCount: Int = {
            switch relic {
            case .lantern: return ClimbRelicEffect.maxLantern
            case .compass: return ClimbRelicEffect.maxCompass
            case .charm: return ClimbRelicEffect.maxCharm
            case .crown: return ClimbRelicEffect.maxCrown
            case .coin: return ClimbRelicEffect.maxCoin
            case .mirror: return ClimbRelicEffect.maxMirror
            }
        }()
        return HStack(spacing: 4) {
            Image(systemName: relic.symbol)
                .font(.system(size: 9, weight: .semibold))
            Text(L(relic.titleKey))
                .font(.system(size: 9, weight: .medium))
            Text("\(count)/\(maxCount)")
                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 7)
        .frame(height: 21)
        .background(
            Capsule().fill(count > 0 ? Palette.accent.opacity(0.13)
                                      : Color.secondary.opacity(0.07))
        )
        .foregroundStyle(count > 0 ? Palette.accent : Color.secondary.opacity(0.7))
        .help(L(relic.detailKey))
    }

    // MARK: 주간 원정대

    private var weeklyTab: some View {
        let plan = controller.weeklyPlan
        let run = controller.currentWeeklyRun

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(hex: "#3D6B9E"),
                                                      Color(hex: "#1B324C")],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                    Image(systemName: "flag.2.crossed")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(L("weekly.title"))
                            .font(.system(size: 16, weight: .bold))
                        Text(WeekClock.rangeDisplay(start: plan.weekStart))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                        statusChip(run)
                    }
                    Text(L("weekly.rule"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        livesChip(run.lives)
                        starChip(run.stars)
                        if run.chestStars > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "shippingbox.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text(LF("weekly.chest.chip", run.chestStars))
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(gold)
                        }
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 6) {
                    if run.completed {
                        Text(L("weekly.complete.note"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color(hex: "#2E7D4F"))
                    } else if run.failed {
                        Button {
                            controller.restartWeeklyRun()
                        } label: {
                            Text(L("weekly.restart"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.darkInk)
                                .padding(.horizontal, 12)
                                .frame(height: 26)
                                .background(Capsule().fill(gold.opacity(0.92)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            controller.startWeeklyStage()
                        } label: {
                            Text(LF("weekly.play", run.stage + 1))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 26)
                                .background(Capsule().fill(Color(hex: "#2E5E8C")))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [Color(hex: "#2E5E8C").opacity(0.13),
                                                  Color(hex: "#2E5E8C").opacity(0.04)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(hex: "#2E5E8C").opacity(0.30), lineWidth: 1))
            )

            VStack(alignment: .leading, spacing: 8) {
                ForEach(plan.stages) { stage in
                    stageRow(stage, run: run)
                }
            }

            Text(L("weekly.note"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func stageRow(_ stage: WeeklyStage, run: WeeklyRun) -> some View {
        let result = run.results[stage.index]
        let isCurrent = !run.completed && !run.failed && run.stage == stage.index
        let locked = !isCurrent && result == nil && !run.completed && !run.failed
            && stage.index > run.stage
        let active = controller.isActiveWeekly(stageIndex: stage.index)

        let border: Color = stage.isBoss ? gold.opacity(0.45)
            : (isCurrent ? Color(hex: "#2E5E8C").opacity(0.55)
                         : Color.secondary.opacity(0.16))

        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(stage.isBoss ? gold.opacity(0.18)
                                       : Color.secondary.opacity(0.10))
                if stage.isBoss {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(gold)
                } else {
                    Text("\(stage.number)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(isCurrent ? Color.primary
                                                   : Color.secondary)
                }
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(stage.isBoss
                         ? LF("weekly.boss.title", L(stage.kind.titleKey))
                         : LF("weekly.stage.title", stage.number, L(stage.kind.titleKey)))
                        .font(.system(size: 12, weight: .semibold))
                    DifficultyBadge(tier: stage.difficulty, compact: true)
                    if active {
                        Text(L("weekly.inprogress"))
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color(hex: "#2E5E8C"))
                            .padding(.horizontal, 5)
                            .frame(height: 13)
                            .background(Capsule().fill(Color(hex: "#2E5E8C").opacity(0.14)))
                    }
                }
                HStack(spacing: 5) {
                    ForEach(Array(stage.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < (result?.met.count ?? 0)
                                 && (result?.met[index] ?? false))
                    }
                }
            }

            Spacer(minLength: 6)

            if let result {
                if result.outcome == .won {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(gold)
                        .help(L("weekly.stage.won"))
                } else {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.danger.opacity(0.75))
                        .help(L("weekly.stage.lost"))
                }
            } else if locked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
            }

            if isCurrent {
                Button {
                    controller.startWeeklyStage()
                } label: {
                    Text(L("weekly.start"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.darkInk)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(gold.opacity(0.9)))
                }
                .buttonStyle(.plain)
                .disabled(active)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(border, lineWidth: 1))
        )
        .opacity(locked ? 0.62 : 1)
    }

    private func statusChip(_ run: WeeklyRun) -> some View {
        let text: String
        let color: Color
        if run.completed {
            text = L("weekly.status.complete"); color = Color(hex: "#2E7D4F")
        } else if run.failed {
            text = L("weekly.status.failed"); color = Palette.danger
        } else if run.stage > 0 {
            text = LF("weekly.status.progress", run.stage, WeeklyPlan.stageCount)
            color = Color(hex: "#2E5E8C")
        } else {
            text = L("weekly.status.new"); color = .secondary
        }
        return Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private func livesChip(_ lives: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<WeeklyPlan.startingLives, id: \.self) { index in
                Image(systemName: index < lives ? "heart.fill" : "heart")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(index < lives ? Palette.danger
                                                   : Color.secondary.opacity(0.4))
            }
            Text(LF("weekly.lives", lives, WeeklyPlan.startingLives))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 시즌

    private var seasonTab: some View {
        let month = controller.seasonMonthStart
        let xp = controller.currentSeasonXP
        let next = SeasonPlan.next(after: xp)
        let claimed = controller.seasonState.claimedCount(month: month)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(hex: "#8C5A12"),
                                                      Color(hex: "#4A2C06")],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(L("season.title"))
                            .font(.system(size: 16, weight: .bold))
                        Text(DailyClock.monthDisplay(month))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(LF("season.claimed", claimed, SeasonPlan.tiers.count))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(gold)
                            .padding(.horizontal, 6)
                            .frame(height: 17)
                            .background(Capsule().fill(gold.opacity(0.13)))
                    }
                    Text(L("season.rule"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Text(LF("season.xp", xp))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        if let next {
                            Text(LF("season.next", next.xp - xp, next.xp))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        } else {
                            Text(L("season.max"))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer(minLength: 6)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [gold.opacity(0.14), gold.opacity(0.04)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(gold.opacity(0.35), lineWidth: 1))
            )

            progressBar(xp: xp, next: next)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(SeasonPlan.tiers) { tier in
                    seasonRow(tier, xp: xp, month: month)
                }
            }

            Text(L("season.note"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func progressBar(xp: Int, next: SeasonTier?) -> some View {
        let target = next?.xp ?? SeasonPlan.tiers.last?.xp ?? 1
        let previous = SeasonPlan.tiers.last { $0.xp <= xp }?.xp ?? 0
        let span = max(1, target - previous)
        let ratio = next == nil ? 1 : min(1, max(0, Double(xp - previous) / Double(span)))

        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.14))
                Capsule()
                    .fill(LinearGradient(colors: [gold.opacity(0.65), gold],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * ratio)
            }
        }
        .frame(height: 6)
        .accessibilityLabel(LF("season.xp", xp))
    }

    private func seasonRow(_ tier: SeasonTier, xp: Int, month: String) -> some View {
        let claimed = controller.isSeasonTierClaimed(tier)
        let claimable = controller.canClaimSeasonTier(tier)
        let reached = xp >= tier.xp

        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(reached ? gold.opacity(0.18) : Color.secondary.opacity(0.10))
                if claimed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(gold)
                } else {
                    Text("\(tier.number)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(reached ? Color.primary : Color.secondary)
                }
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(LF("season.tier", tier.number))
                    .font(.system(size: 12, weight: .semibold))
                Text(LF("season.need", tier.xp))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            HStack(spacing: 3) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(gold)
                Text("+\(tier.stars)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
            }

            if claimed {
                Text(L("season.done"))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 56)
            } else {
                Button {
                    controller.claimSeasonTier(tier)
                } label: {
                    Text(claimable ? L("season.claim") : L("season.locked"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(claimable ? Palette.darkInk : Color.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(claimable ? gold.opacity(0.9)
                                                             : Color.secondary.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .disabled(!claimable)
                .frame(width: 76)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(claimable ? gold.opacity(0.55) : Color.secondary.opacity(0.16),
                            lineWidth: 1))
        )
        .opacity(reached || claimed ? 1 : 0.66)
    }

    // MARK: 앨범

    private var albumTab: some View {
        let album = controller.albumState

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(hex: "#4E7A5A"),
                                                      Color(hex: "#24402C")],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                    Image(systemName: "rectangle.stack.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(L("album.title"))
                            .font(.system(size: 16, weight: .bold))
                        Text(LF("album.progress", album.collected, AlbumCatalog.total))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(gold)
                            .padding(.horizontal, 6)
                            .frame(height: 17)
                            .background(Capsule().fill(gold.opacity(0.13)))
                        if album.complete {
                            Text(L("album.complete"))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color(hex: "#2E7D4F"))
                        }
                    }
                    Text(L("album.rule"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(gold)
                        Text(LF("album.stars", album.stars))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 6)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [Color(hex: "#2E7D4F").opacity(0.13),
                                                  Color(hex: "#2E7D4F").opacity(0.04)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(hex: "#2E7D4F").opacity(0.32), lineWidth: 1))
            )

            ForEach(Suit.allCases, id: \.self) { suit in
                suitSection(suit, album: album)
            }
        }
    }

    private func suitSection(_ suit: Suit, album: AlbumState) -> some View {
        let cards = AlbumCatalog.cards(for: suit)
        let count = album.count(for: suit)
        let done = count >= AlbumCatalog.perSuit

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("\(suit.symbol)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(suit.isRed ? Palette.red : Palette.black)
                Text(L(suit.nameKey))
                    .font(.system(size: 12, weight: .semibold))
                Text("\(count)/\(AlbumCatalog.perSuit)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                if done {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8))
                        Text(L("album.suit.done"))
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(gold)
                }
                Spacer(minLength: 0)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4),
                                     count: 13),
                      spacing: 4) {
                ForEach(cards) { card in
                    albumTile(card, collected: album.isCollected(card))
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(done ? gold.opacity(0.45) : Color.secondary.opacity(0.16),
                            lineWidth: 1))
        )
    }

    private func albumTile(_ card: AlbumCard, collected: Bool) -> some View {
        VStack(spacing: 0) {
            Text(card.rank.label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
            Text(card.suit.symbol)
                .font(.system(size: 8, weight: .semibold))
        }
        .foregroundStyle(collected
                         ? (card.suit.isRed ? Palette.red : Palette.black)
                         : Color.secondary.opacity(0.35))
        .frame(maxWidth: .infinity)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(collected ? Palette.cardFace
                                : Color.secondary.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .stroke(collected ? Palette.cardLine
                                      : Color.secondary.opacity(0.16),
                            lineWidth: 0.6))
        )
        .help(collected ? card.description : L("album.locked"))
    }

    // MARK: 퍼즐 랩

    private var puzzleTab: some View {
        let solved = controller.puzzleState.solvedCount
        let par = controller.puzzleState.parCount

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(hex: "#5E4A8C"),
                                                      Color(hex: "#2C2244")],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(L("puzzle.title"))
                            .font(.system(size: 16, weight: .bold))
                        Text(LF("puzzle.solved", solved, PuzzleCatalog.all.count))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(gold)
                            .padding(.horizontal, 6)
                            .frame(height: 17)
                            .background(Capsule().fill(gold.opacity(0.13)))
                        Text(LF("puzzle.par.count", par))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(hex: "#5E4A8C"))
                            .padding(.horizontal, 6)
                            .frame(height: 17)
                            .background(Capsule().fill(Color(hex: "#5E4A8C").opacity(0.13)))
                    }
                    Text(L("puzzle.rule"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [Color(hex: "#5E4A8C").opacity(0.13),
                                                  Color(hex: "#5E4A8C").opacity(0.04)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(hex: "#5E4A8C").opacity(0.32), lineWidth: 1))
            )

            ForEach(GameKind.allCases, id: \.self) { kind in
                puzzleSection(kind)
            }
        }
    }

    private func puzzleSection(_ kind: GameKind) -> some View {
        let puzzles = controller.puzzles(for: kind)
        let solved = puzzles.filter {
            controller.puzzleResult(id: $0.id)?.outcome == .won
        }.count
        let unresolved = puzzles.filter { puzzle in
            guard let result = controller.puzzleResult(id: puzzle.id) else { return false }
            return result.outcome != .won || result.stars < puzzle.goals.count
        }.count

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L(kind.titleKey))
                    .font(.system(size: 12, weight: .semibold))
                Text("\(solved)/\(puzzles.count)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                if unresolved > 0 {
                    Text(LF("retry.section.unresolved", unresolved))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Palette.danger)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                ForEach(puzzles) { puzzle in
                    puzzleTile(puzzle)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(solved == puzzles.count ? gold.opacity(0.45)
                                                    : Color.secondary.opacity(0.16),
                            lineWidth: 1))
        )
    }

    private func puzzleTile(_ puzzle: PuzzleDef) -> some View {
        let result = controller.puzzleResult(id: puzzle.id)
        let active = controller.isActivePuzzle(id: puzzle.id)
        let won = result?.outcome == .won
        let parMet = won && (result?.met.count ?? 0) > 1 && (result?.met[1] ?? false)
        let badge = result?.badgeKind

        return Button {
            controller.startPuzzle(id: puzzle.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(LF("puzzle.number", puzzle.number))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                    DifficultyBadge(tier: puzzle.difficulty, compact: true)
                    Spacer(minLength: 2)
                    resultStars(result)
                }

                HStack(spacing: 4) {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 8, weight: .semibold))
                    Text(LF("puzzle.par", puzzle.parMoves))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                    if let result {
                        Text(LF("puzzle.best", result.moves))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 2)
                    if parMet {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(gold)
                            .help(L("puzzle.par.met"))
                    }
                    if let badge, badge != .cleared {
                        Image(systemName: badge == .failed
                              ? "xmark.circle.fill" : "star.leadinghalf.filled")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(badge.color)
                            .help(L(badge.titleKey))
                    }
                    if active {
                        Text(L("weekly.inprogress"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(hex: "#5E4A8C"))
                    } else {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(gold)
                    }
                }
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.55))
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .stroke(puzzleStroke(parMet: parMet, badge: badge),
                                lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
        .help(result == nil ? L("action.play") : L("action.replay"))
    }

    private func puzzleStroke(parMet: Bool, badge: ChallengeBadgeKind?) -> Color {
        if badge == .failed { return Palette.danger.opacity(0.38) }
        if badge == .partial { return gold.opacity(0.42) }
        return parMet ? gold.opacity(0.45) : Color.secondary.opacity(0.12)
    }

    // MARK: 공통 조각

    private func goalChip(_ goal: DailyGoal, met: Bool) -> some View {
        let color = met ? Color(hex: "#2E7D4F") : Color.secondary
        return HStack(spacing: 3) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 8, weight: .semibold))
            Text(goal.label)
                .font(.system(size: 9, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .frame(height: 16)
        .background(Capsule().fill(color.opacity(0.10)))
    }

    private func resultStars(_ result: DailyResult?) -> some View {
        let stars = result?.stars ?? 0
        return HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < stars ? "star.fill" : "star")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(index < stars ? gold
                                                          : Color.secondary.opacity(0.35))
            }
        }
    }

    private func starChip(_ stars: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(gold)
            Text(LF("weekly.stars.total", stars))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}
