// RootView.swift — 상단 바·카드 판·하단 바·결과 패널.

import SwiftUI
import MSolitaireKit

struct RootView: View {
    @ObservedObject var controller: GameController
    @Environment(\.scenePhase) private var scenePhase
    /// 상단 난이도 배지에서 연 선택 상자.
    @State private var showDifficultyPicker = false

    var body: some View {
        let _ = controller.revision

        VStack(spacing: 0) {
            topBar
            if let info = controller.activeChallengeInfo {
                challengeBanner(info)
            }
            ZStack {
                BoardView(controller: controller)
                if controller.showWin {
                    resultPanel(won: true)
                } else if controller.showLost {
                    resultPanel(won: false)
                }
                if let id = controller.achievementToastID,
                   let status = controller.achievementStatus(id: id) {
                    achievementToast(status)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 12)
                }
            }
            .animation(.easeOut(duration: 0.2), value: controller.achievementToastID)
            bottomBar
        }
        .background(Palette.chrome)
        .frame(minWidth: 960, minHeight: 680)
        .sheet(isPresented: $controller.showSettings) {
            SettingsView(controller: controller)
        }
        .sheet(isPresented: $controller.showStats) {
            StatsView(controller: controller)
        }
        .sheet(isPresented: $controller.showDaily) {
            DailyView(controller: controller)
        }
        .sheet(isPresented: $controller.showStarClub) {
            StarClubView(controller: controller)
        }
        .sheet(isPresented: $controller.showCollections) {
            CollectionsView(controller: controller)
        }
        .sheet(isPresented: $controller.showJourney) {
            JourneyView(controller: controller, tab: $controller.journeyTab)
        }
        .sheet(isPresented: $controller.showHelp) {
            HelpView(controller: controller)
        }
        .alert(newGameAlertTitle, isPresented: $controller.showNewConfirm) {
            Button(L("action.cancel"), role: .cancel) {
                controller.cancelPendingNewGame()
            }
            Button(L("action.new"), role: .destructive) {
                controller.confirmPendingNewGame()
            }
        } message: {
            Text(newGameAlertBody)
        }
        .alert(L("confirm.restart.title"), isPresented: $controller.showRestartConfirm) {
            Button(L("action.cancel"), role: .cancel) {
                controller.cancelRestart()
            }
            Button(L("action.restart"), role: .destructive) {
                controller.confirmRestart()
            }
        } message: {
            Text(restartConfirmBody)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.saveNow() }
        }
    }

    private var newGameAlertTitle: String {
        if controller.pendingOptions != nil {
            return L("confirm.difficulty.title")
        }
        return controller.pendingNewKind != nil && controller.pendingNewKind != controller.kind
            ? L("confirm.switch.title") : L("confirm.new.title")
    }

    private var newGameAlertBody: String {
        if controller.pendingOptions != nil {
            return controller.activeChallenge != nil
                ? L("confirm.difficulty.challenge") : L("confirm.difficulty.body")
        }
        return L("confirm.new.body")
    }

    private var restartConfirmBody: String {
        guard let active = controller.activeChallenge else {
            return L("confirm.restart.body")
        }
        return active.mode == .collection
            ? L("confirm.restart.collection") : L("confirm.restart.challenge")
    }

    // MARK: 상단 바

    private var topBar: some View {
        HStack(spacing: 16) {
            Menu {
                ForEach(Array(GameKind.allCases.enumerated()), id: \.element) { index, kind in
                    Button {
                        controller.requestNewGame(kind: kind)
                    } label: {
                        Text("\(L(kind.titleKey)) · \(L(DifficultyScale.titleKey(controller.difficultyTier(for: kind))))  ⌘\(index + 1)")
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(L(controller.kind.titleKey))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.textDim)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Text(L(controller.kind.subtitleKey))
                .font(.system(size: 12))
                .foregroundStyle(Palette.textDim)

            difficultyBadge

            Spacer(minLength: 12)

            activePlayChip

            dailyChip
                .padding(.trailing, 4)

            treasureChip
                .padding(.trailing, 4)

            statTile(L("hud.score"), value: "\(controller.score)", width: 76)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                statTile(L("hud.time"), value: controller.elapsedText, width: 66)
            }
            .help(L("hud.time.help"))
            statTile(L("hud.moves"), value: "\(controller.moves)", width: 58)
            if controller.kind == .pyramid {
                statTile(L("hud.passes"), value: "\(controller.game.passes + 1)/3", width: 54)
            }
            if controller.kind == .triPeaks {
                statTile(L("hud.streak"), value: "\(controller.game.streak)", width: 52)
            }
        }
        .padding(.horizontal, 20)
        .frame(height: Metrics.topBar)
        .background(Palette.chrome)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.chromeLine.opacity(0.45)).frame(height: 1)
        }
    }

    /// 클론다이크·스파이더는 배지를 눌러 난이도를 바로 바꾼다. 다른 게임은 배지만 보여 준다.
    @ViewBuilder
    private var difficultyBadge: some View {
        let variants = controller.difficultyVariants
        if variants.count > 1 {
            Button {
                showDifficultyPicker.toggle()
            } label: {
                HStack(spacing: 4) {
                    DifficultyBadge(tier: controller.currentDifficultyTier, compact: true)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Palette.textDim)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(L("difficulty.change.help"))
            .popover(isPresented: $showDifficultyPicker, arrowEdge: .bottom) {
                DifficultyPickerView(controller: controller, variants: variants) { variant in
                    showDifficultyPicker = false
                    guard !controller.isCurrentVariant(variant) else { return }
                    controller.requestNewGame(kind: variant.kind, options: variant.options)
                }
            }
        } else {
            DifficultyBadge(tier: controller.currentDifficultyTier, compact: true)
        }
    }

    private func statTile(_ title: String, value: String, width: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Palette.textDim)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.textPrimary)
        }
        .frame(width: width, alignment: .trailing)
    }

    // MARK: 지금 하는 모험

    /// 진행 중인 모험을 보드에 표시하고, 누르면 그 판으로 돌아간다.
    @ViewBuilder
    private var activePlayChip: some View {
        if let info = controller.activePlayInfo {
            Button {
                controller.resumeActivePlay()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: bannerSymbol(info.mode))
                        .font(.system(size: 10, weight: .semibold))
                    Text(info.chipTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: info.paused ? "pause.fill" : "arrow.uturn.backward")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(info.paused ? Palette.accent : Palette.textDim)
                }
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(Capsule().fill(Palette.accent.opacity(0.14)))
                .overlay(Capsule().stroke(Palette.accent.opacity(0.42), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(ChipPressStyle())
            .help(info.paused ? L("climb.resume") : L("play.now.help"))
            .accessibilityLabel("\(L("play.now.help")) · \(info.title)")
            .contextMenu {
                Button(L("play.hub")) {
                    controller.openActivePlayHub()
                }
            }
            .padding(.trailing, 4)
        }
    }

    // MARK: 오늘의 도전

    private var dailyChip: some View {
        Button {
            controller.showDaily = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .semibold))
                Text(controller.dailyChipText)
                    .font(.system(size: 12, weight: .medium))
                if controller.dailyStarsToday > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8))
                        Text("\(controller.dailyStarsToday)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    }
                    .foregroundStyle(Palette.accent)
                }
            }
            .foregroundStyle(Palette.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Palette.accent.opacity(0.14)))
            .overlay(Capsule().stroke(Palette.accent.opacity(0.42), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(L("action.daily"))
    }

    /// 오늘의 보물 진행 칩. 자유 플레이·일일 도전에서만 보인다.
    @ViewBuilder
    private var treasureChip: some View {
        if let hunt = controller.currentTreasureHunt {
            let count = controller.treasureCollectedCount
            let claimed = controller.treasureClaimed
            let complete = count >= TreasureHunt.count
            HStack(spacing: 5) {
                Image(systemName: claimed ? "checkmark.seal.fill"
                                          : (complete ? "diamond.fill" : "diamond"))
                    .font(.system(size: 10, weight: .semibold))
                Text("\(count)/\(TreasureHunt.count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                if !claimed {
                    Text(hunt.keys.map(\.description).joined(separator: " "))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(claimed || complete ? Palette.treasure : Palette.textPrimary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(Capsule().fill(Palette.treasure.opacity(complete ? 0.20 : 0.10)))
            .overlay(Capsule().stroke(Palette.treasure.opacity(complete ? 0.65 : 0.30),
                                      lineWidth: 1))
            .help(L("treasure.help"))
        }
    }

    private func challengeBanner(_ info: ActiveChallengeInfo) -> some View {
        HStack(spacing: 9) {
            Image(systemName: bannerSymbol(info.mode))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.accent)
            Text(info.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)

            DifficultyBadge(tier: info.difficultyTier, onDark: true, compact: true)

            Text(L(info.labelKey))
                .font(.system(size: 9, weight: .bold))
                .tracking(0.4)
                .foregroundStyle(info.ranked ? Palette.accent : Palette.textDim)
                .padding(.horizontal, 6)
                .frame(height: 16)
                .background(Capsule().fill(Color.white.opacity(0.10)))

            Rectangle()
                .fill(Palette.chromeLine.opacity(0.30))
                .frame(width: 1, height: 14)
                .padding(.horizontal, 2)

            ForEach(Array(info.goals.enumerated()), id: \.offset) { _, goal in
                HStack(spacing: 4) {
                    Image(systemName: "star")
                        .font(.system(size: 9, weight: .bold))
                    Text(goal.shortLabel)
                        .font(.system(size: 11))
                        .lineLimit(1)
                }
                .foregroundStyle(Palette.textDim)
            }

            if let twist = info.twist {
                Rectangle()
                    .fill(Palette.chromeLine.opacity(0.30))
                    .frame(width: 1, height: 14)
                    .padding(.horizontal, 2)

                HStack(spacing: 4) {
                    Image(systemName: twist.icon)
                        .font(.system(size: 9, weight: .bold))
                    Text(L(twist.titleKey))
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(Palette.treasure)
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(Capsule().fill(Palette.treasure.opacity(0.14)))
                .help(L(twist.detailKey))
            }

            Spacer(minLength: 8)

            if info.mode != .daily && info.mode != .event {
                Button {
                    controller.openActivePlayHub()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                        .frame(width: 24, height: 20)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .help(L("play.hub"))
            }

            Button {
                controller.showDaily = true
            } label: {
                Text(L("action.daily"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.horizontal, 9)
                    .frame(height: 20)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .frame(height: 30)
        .background(Color(hex: "#0A1A12"))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.chromeLine.opacity(0.25)).frame(height: 1)
        }
    }

    private func bannerSymbol(_ mode: ChallengeMode) -> String {
        switch mode {
        case .daily: return "calendar"
        case .event: return "sparkles"
        case .collection: return "square.stack.3d.up"
        case .weekly: return "flag.2.crossed"
        case .puzzle: return "puzzlepiece.extension"
        case .climb: return "figure.stairs"
        }
    }

    private func achievementToast(_ status: AchievementStatus) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Palette.accent.opacity(0.18))
                Image(systemName: status.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text(L("badge.unlocked").uppercased())
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Palette.accent)
                Text(L(status.titleKey))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 13))
                .foregroundStyle(Palette.accent.opacity(0.8))
        }
        .padding(.horizontal, 12)
        .frame(width: 280, height: 48)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(hex: "#101815").opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Palette.accent.opacity(0.38), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: 하단 바

    private var bottomBar: some View {
        HStack(spacing: 10) {
            ChromeButton(title: L("action.new"), systemImage: "plus.rectangle.on.rectangle") {
                controller.requestNewGame()
            }
            ChromeButton(title: L("action.restart"), systemImage: "arrow.counterclockwise") {
                controller.requestRestart()
            }
            ChromeButton(title: L("action.undo"), systemImage: "arrow.uturn.backward") {
                controller.undo()
            }
            .disabled(!controller.canUndo)

            ChromeButton(title: L("action.hint"), systemImage: "lightbulb") {
                controller.showHint()
            }
            .disabled(!controller.canHint)

            Spacer()

            ChromeButton(title: L("action.settings"), systemImage: "gearshape") {
                controller.showSettings = true
            }
            ChromeButton(title: L("action.stats"), systemImage: "chart.bar") {
                controller.showStats = true
            }
            ChromeButton(title: L("action.journey"), systemImage: "map") {
                controller.resumeActivePlay()
            }
            ChromeButton(title: L("action.collections"), systemImage: "square.stack.3d.up") {
                controller.showCollections = true
            }
            ChromeButton(title: L("action.starclub"), systemImage: "star.circle") {
                controller.showStarClub = true
            }
            ChromeButton(title: L("action.help"), systemImage: "questionmark.circle") {
                controller.showHelp = true
            }
        }
        .padding(.horizontal, 20)
        .frame(height: Metrics.bottomBar)
        .background(Palette.chrome)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.chromeLine.opacity(0.45)).frame(height: 1)
        }
    }

    // MARK: 결과 패널

    private func resultPanel(won: Bool) -> some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: won ? "crown.fill" : "flag.checkered")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(won ? Palette.accent : Palette.textDim)
                Text(L(won ? "win.title" : "lost.title"))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                if !won {
                    Text(L("lost.body"))
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textDim)
                }
                HStack(spacing: 28) {
                    panelStat(L("win.score"), "\(controller.score)")
                    panelStat(L("win.time"), controller.elapsedText)
                    panelStat(L("win.moves"), "\(controller.moves)")
                }
                .padding(.vertical, 4)

                if let summary = controller.lastChallengeSummary {
                    challengeSummary(summary)
                }

                HStack(spacing: 10) {
                    if !won {
                        Button {
                            controller.undo()
                        } label: {
                            Text(L("action.undo"))
                        }
                        .buttonStyle(PanelButtonStyle(prominent: false))
                        .disabled(!controller.canUndo)
                    }

                    if let summary = controller.lastChallengeSummary {
                        let choosingRelic = summary.mode == .climb && !summary.climbOffer.isEmpty
                        if !choosingRelic {
                            Button {
                                controller.returnToChallengeList()
                            } label: {
                                Text(backLabel(summary.mode))
                            }
                            .buttonStyle(PanelButtonStyle(prominent: true))
                        } else {
                            Button {
                                controller.skipClimbRelic()
                            } label: {
                                Text(L("climb.skip"))
                            }
                            .buttonStyle(PanelButtonStyle(prominent: false))
                        }

                        if summary.mode == .weekly {
                            if summary.weeklyCompleted {
                                Text(LF("weekly.chest.result", summary.weeklyChestStars))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.treasure)
                            } else if summary.weeklyFailed {
                                Button {
                                    controller.restartWeeklyRun()
                                } label: {
                                    Text(L("weekly.restart"))
                                }
                                .buttonStyle(PanelButtonStyle(prominent: false))
                            } else {
                                Button {
                                    controller.startNextWeeklyStage()
                                } label: {
                                    Text(won ? L("weekly.continue") : L("weekly.retry"))
                                }
                                .buttonStyle(PanelButtonStyle(prominent: true))
                            }
                        }
                    } else {
                        Button {
                            controller.newGame()
                        } label: {
                            Text(L("action.new"))
                        }
                        .buttonStyle(PanelButtonStyle(prominent: true))
                    }

                    if !won, controller.lastChallengeSummary != nil {
                        Button {
                            controller.closeResultPanel()
                            controller.openJourney(.retry)
                        } label: {
                            Text(L("retry.open"))
                        }
                        .buttonStyle(PanelButtonStyle(prominent: false))
                    }

                    Button {
                        controller.closeResultPanel()
                    } label: {
                        Text(L("action.close"))
                    }
                    .buttonStyle(PanelButtonStyle(prominent: false))

                    if won {
                        Button {
                            controller.showStats = true
                        } label: {
                            Text(L("action.stats"))
                        }
                        .buttonStyle(PanelButtonStyle(prominent: false))
                    }
                }
            }
            .padding(30)
            .frame(width: 460)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(hex: "#101815").opacity(0.97))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Palette.chromeLine.opacity(0.55), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.4), radius: 30, y: 12)
        }
    }

    private func backLabel(_ mode: ChallengeMode) -> String {
        switch mode {
        case .collection: return L("action.backCollections")
        case .daily, .event: return L("action.backDaily")
        case .weekly: return L("weekly.back")
        case .puzzle: return L("puzzle.back")
        case .climb: return L("climb.back")
        }
    }

    private func panelStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(Palette.textDim)
            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.textPrimary)
        }
    }

    private func challengeSummary(_ summary: ChallengeSummary) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: bannerSymbol(summary.mode))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                Text(summary.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(L(summary.labelKey))
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(summary.ranked ? Palette.accent : Palette.textDim)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(0..<summary.result.met.count, id: \.self) { index in
                        Image(systemName: summary.result.met[index] ? "star.fill" : "star")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(summary.result.met[index]
                                             ? Palette.accent
                                             : Palette.textDim.opacity(0.6))
                    }
                }
            }

            ForEach(Array(summary.goals.enumerated()), id: \.offset) { index, goal in
                let met = index < summary.result.met.count && summary.result.met[index]
                HStack(spacing: 6) {
                    Image(systemName: met ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 9))
                        .foregroundStyle(met ? Palette.accent : Palette.textDim.opacity(0.6))
                    Text(goal.label)
                        .font(.system(size: 10))
                        .foregroundStyle(met ? Palette.textPrimary : Palette.textDim)
                    Spacer()
                }
            }

            if !summary.ranked {
                Text(L("challenge.practice.note"))
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if summary.treasureCount > 0 || summary.twist != nil {
                HStack(spacing: 6) {
                    if summary.treasureCount > 0 {
                        bonusChip(icon: "diamond.fill",
                                  text: LF("result.treasure", summary.treasureCount,
                                           TreasureHunt.count),
                                  done: summary.treasureClaimed)
                    }
                    if let twist = summary.twist {
                        bonusChip(icon: twist.icon, text: L(twist.titleKey),
                                  done: summary.twistMet)
                    }
                    Spacer(minLength: 0)
                }
            }

            if summary.weeklyStage > 0 || controller.lastAlbumCard != nil {                HStack(spacing: 6) {
                    if summary.weeklyStage > 0 {
                        bonusChip(icon: "flag.2.crossed",
                                  text: LF("weekly.stage.chip", summary.weeklyStage,
                                           summary.weeklyTotal),
                                  done: summary.weeklyCompleted)
                        if summary.weeklyChestStars > 0 {
                            bonusChip(icon: "shippingbox.fill",
                                      text: LF("weekly.chest.chip",
                                               summary.weeklyChestStars),
                                      done: true)
                        }
                    }
                    if let card = controller.lastAlbumCard {
                        bonusChip(icon: "rectangle.stack.badge.plus",
                                  text: LF("album.gained", card.description),
                                  done: true)
                    }
                    Spacer(minLength: 0)
                }
            }

            if let climb = summary.climbSummary {
                climbSummaryBlock(climb, offer: summary.climbOffer)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Palette.chromeLine.opacity(0.22), lineWidth: 1)
                )
        )
    }

    private func climbSummaryBlock(_ climb: ClimbSummary, offer: [ClimbRelic]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                bonusChip(icon: "figure.stairs",
                          text: LF("climb.lap.chip", climb.lap), done: true)
                bonusChip(icon: "checkmark.circle.fill",
                          text: LF("climb.wins.chip", climb.wins), done: true)
                bonusChip(icon: "star.fill",
                          text: "\(climb.score)", done: true)
                if climb.newBestScore { bonusChip(icon: "trophy.fill", text: L("climb.best"), done: true) }
                Spacer(minLength: 0)
            }
            if !offer.isEmpty {
                Text(L("climb.relic.pick"))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
                HStack(spacing: 6) {
                    ForEach(offer, id: \.self) { relic in
                        Button {
                            controller.chooseClimbRelic(relic)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: relic.symbol)
                                    .font(.system(size: 9, weight: .semibold))
                                Text(L(relic.titleKey))
                                    .font(.system(size: 9, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 7)
                            .frame(height: 22)
                            .background(Capsule().fill(Palette.accent.opacity(0.14)))
                            .foregroundStyle(Palette.accent)
                        }
                        .buttonStyle(.plain)
                        .help(L(relic.detailKey))
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func bonusChip(icon: String, text: String, done: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: done ? "checkmark.seal.fill" : icon)
                .font(.system(size: 8, weight: .semibold))
            Text(text)
                .font(.system(size: 9, weight: .medium))
        }
        .foregroundStyle(done ? Palette.treasure : Palette.textDim)
        .padding(.horizontal, 7)
        .frame(height: 18)
        .background(Capsule().fill((done ? Palette.treasure : Palette.textDim).opacity(0.12)))
    }
}

// MARK: - 버튼

struct ChromeButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(isEnabled ? Palette.controlFG : Palette.controlDisabled)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Palette.controlBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(title)
    }
}

struct PanelButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(prominent ? Color(hex: "#1A1408") : Palette.textPrimary)
            .padding(.horizontal, 18)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(prominent ? Palette.accent : Color.white.opacity(0.12))
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// 상단 칩용. 클릭이 먹었는지 보이도록 살짝 눌리는 느낌만 준다.
struct ChipPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
