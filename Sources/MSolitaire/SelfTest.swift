// SelfTest.swift — 창을 띄우지 않고 화면·상태·저장을 검증한다.
// 실행: swift run MS-Solitaire --selftest

import SwiftUI
import AppKit
import QuartzCore
import MSolitaireKit

@MainActor
enum SelfTest {
    private static var passed = 0
    private static var failed = 0
    private static var failures: [String] = []

    // MARK: - PNG 렌더 (눈으로 확인용)

    static func shots(_ directory: String) -> Int32 {
        let temp = NSTemporaryDirectory() + "ms-solitaire-shots-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        setenv("MS_SOLITAIRE_DATA_DIR", temp, 1)
        setenv("MS_SOLITAIRE_DISABLE_SOUND", "1", 1)
        GameController.dataDirectoryOverride = URL(fileURLWithPath: temp, isDirectory: true)
        defer {
            GameController.dataDirectoryOverride = nil
            unsetenv("MS_SOLITAIRE_DATA_DIR")
            unsetenv("MS_SOLITAIRE_DISABLE_SOUND")
            try? FileManager.default.removeItem(atPath: temp)
        }

        let dir = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // 이전에 만든 참고 PNG(01-….png)만 지우고 새로 만든다.
        if let existing = try? FileManager.default.contentsOfDirectory(at: dir,
                                                                     includingPropertiesForKeys: nil) {
            for file in existing where file.pathExtension == "png"
                && file.lastPathComponent.range(of: #"^\d\d-.*\.png$"#,
                                                options: .regularExpression) != nil {
                try? FileManager.default.removeItem(at: file)
            }
        }

        let controller = GameController()
        controller.settings.language = .ko
        var index = 1

        // 보드는 벡터 뒷면을 그리지 않는다. `ImageRenderer` 표본에서도 실제
        // 비트맵 뒷면이 보이도록 미리 구워 둔다(없으면 단색 폴백이 찍힌다).
        for key in backKeys {
            if let theme = backThemes[key] {
                _ = CardBackImage.image(style: key, theme: theme, size: Metrics.cardSize,
                                        displayScale: 2)
            }
        }

        func emit<V: View>(_ name: String, _ view: V) {
            let file = String(format: "%02d-%@.png", index, name)
            write(view: view, to: dir.appendingPathComponent(file))
            index += 1
        }

        func board(_ kind: GameKind) {
            emit("\(kind.rawValue)-\(controller.settings.table)",
                 RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH))
        }

        for kind in GameKind.allCases {
            controller.newGame(kind: kind)
            for (theme, back) in [("green", "lattice"), ("blue", "rays"), ("dark", "dots")] {
                controller.settings.table = theme
                controller.settings.back = back
                board(kind)
            }
        }

        // 스파이더 런 선택: 선택 테두리가 카드마다 겹쳐 그려지지 않고 런 전체를
        // 한 번에 감싸는지 눈으로 확인하는 표본(K·Q 위, J~8 선택).
        controller.newGame(kind: .spider)
        clear(controller.game)
        put(controller.game, .tableau, 0,
            [card(.king, .hearts), card(.queen, .spades), card(.jack, .spades),
             card(.ten, .spades), card(.nine, .spades), card(.eight, .spades)])
        put(controller.game, .tableau, 1, [card(.two, .clubs), card(.seven, .hearts)])
        put(controller.game, .tableau, 2, [card(.three, .diamonds), card(.six, .clubs)])
        controller.selection = Selection(pile: PileID(.tableau, 0), index: 2)
        controller.bump()
        emit("spider-selection-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        // 클론다이크·프리셀도 같은 런 선택 경로를 쓴다. 카드마다 테두리가 겹치지
        // 않는지 함께 확인하는 표본(두 게임 모두 K·Q 위, J~8 선택).
        for kind in [GameKind.klondike, .freeCell] {
            controller.newGame(kind: kind)
            clear(controller.game)
            put(controller.game, .tableau, 0,
                [card(.king, .hearts), card(.queen, .spades), card(.jack, .hearts),
                 card(.ten, .spades), card(.nine, .hearts), card(.eight, .spades)])
            controller.selection = Selection(pile: PileID(.tableau, 0), index: 2)
            controller.bump()
            emit("\(kind.rawValue)-selection-ko", RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH))
        }

        // 피라미드는 더미당 카드 한 장이라 선택이 겹치지 않는다. 한 장 선택
        // 테두리가 그대로 그려지는지 확인하는 표본.
        // 보물 카드는 금색 고리가 함께 그려져 선택 테두리와 구분이 어려우므로
        // 아래 줄부터 보물이 아닌 카드를 골라 선택 테두리만 보이게 한다.
        // 트라이픽스는 선택 상태 없이 누르는 즉시 카드를 걷으므로 해당 없음.
        controller.newGame(kind: .pyramid)
        let pyramidTarget = (0..<Pyramid.slotCount).reversed()
            .map { PileID(.pyramid, $0) }
            .first { id in
                guard let card = controller.game.pile(id).first else { return false }
                return !controller.isTreasure(card)
            }
        if let pile = pyramidTarget {
            controller.selection = Selection(pile: pile, index: 0)
        }
        controller.bump()
        emit("pyramid-selection-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        controller.newGame(kind: .klondike)
        for (theme, back) in [("wine", "chevron"), ("ocean", "stars"), ("plum", "waves")] {
            controller.settings.table = theme
            controller.settings.back = back
            board(.klondike)
        }

        // 카드 앞면 확대 — 모서리 인덱스와 첫 핍의 간격, 스페이드/클럽 한 붓 경로 확인용.
        emit("card-probe",
             VStack(spacing: 18) {
                 HStack(spacing: 18) {
                     CardFaceProbe(rank: .eight, suit: .spades, scale: 2.4)
                     CardFaceProbe(rank: .four, suit: .spades, scale: 2.4)
                     CardFaceProbe(rank: .ten, suit: .spades, scale: 2.4)
                     CardFaceProbe(rank: .nine, suit: .spades, scale: 2.4)
                 }
                 HStack(spacing: 18) {
                     CardFaceProbe(rank: .seven, suit: .hearts, scale: 2.4)
                     CardFaceProbe(rank: .ten, suit: .diamonds, scale: 2.4)
                     CardFaceProbe(rank: .three, suit: .clubs, scale: 2.4)
                     CardFaceProbe(rank: .ace, suit: .spades, scale: 2.4)
                 }
             }
             .padding(18)
             .background(Color(hex: "#1E5B3A")))

        controller.settings.table = "green"
        controller.settings.back = "lattice"
        emit("settings-ko", SettingsView(controller: controller).frame(width: 540, height: 640))
        emit("help-ko", HelpView(controller: controller)
                .environment(\.snapshotRender, true))

        // 별 클럽·도전 화면용 진행 데이터.
        let today = DailyClock.todayKey()
        var daily = DailyState()
        for offset in 0..<14 {
            let day = DailyClock.offset(today, by: -offset)
            for (position, kind) in GameKind.allCases.enumerated() {
                let stars = (offset + position) % 4
                let outcome: DailyOutcome
                if offset == 0 && position == 4 {
                    outcome = .lost
                } else if offset == 1 && position >= 3 {
                    outcome = .lost
                } else if offset == 2 && position == 2 {
                    outcome = .abandoned
                } else {
                    outcome = .won
                }
                let met = (0..<3).map { $0 < (outcome == .won ? stars : 0) }
                daily.recordDaily(day: day, kind: kind,
                                  result: DailyResult(outcome: outcome, score: 900,
                                                      time: 200, moves: 40, met: met))
            }
            let eventStars = (offset + 2) % 4
            let eventOutcome: DailyOutcome = offset == 3 ? .lost : .won
            daily.recordEvent(day: day,
                              result: DailyResult(outcome: eventOutcome, score: 1_200,
                                                  time: 180, moves: 35,
                                                  met: (0..<3).map {
                                                      $0 < (eventOutcome == .won
                                                            ? eventStars : 0)
                                                  }))
            // v0.5 보물·변형 표본: 오늘은 클론다이크 보물 완성, 어제는 스파이더.
            if offset < 3 {
                let treasureKind = offset == 0 ? GameKind.spider : GameKind.freeCell
                daily.recordTreasure(day: day, kind: treasureKind)
                daily.recordTwist(day: day)
            }
        }
        var missionDay = MissionDay()
        missionDay.finished = 2
        missionDay.wins = 1
        missionDay.cleanWins = 1
        missionDay.noHintWins = 1
        missionDay.score = 1_400
        missionDay.dailyWins = 1
        daily.setMissionDay(missionDay, for: today)
        var stats = Stats()
        for (position, kind) in GameKind.allCases.enumerated() {
            let variants = StatVariants.all(for: kind)
            for win in 0..<(12 + position * 7) {
                let variant = variants[win % variants.count]
                stats.recordWin(kind, options: variant.options,
                                score: 800 + win * 10, time: 300 - position * 10)
            }
        }
        // v0.7.4 이전 기록 표본: 클론다이크에 난이도를 알 수 없는 3판이 남아 있다.
        var legacyKlondike = stats.games[GameKind.klondike.rawValue] ?? GameStat()
        legacyKlondike.played += 3
        legacyKlondike.won += 2
        stats.games[GameKind.klondike.rawValue] = legacyKlondike
        var achievements = AchievementState()
        achievements.cleanWins = 8
        controller.restoreProgress(stats: stats, daily: daily, achievements: achievements)

        emit("stats-ko", StatsView(controller: controller))
        emit("daily-ko", DailyView(controller: controller)
                .environment(\.snapshotRender, true))
        emit("daily-past-ko",
             DailyView(controller: controller,
                       initialDay: controller.dailyWindowStart)
                .environment(\.snapshotRender, true))

        // 보물 금테 표본: 오늘의 보물 3장을 앞면으로 펼치고 일반 카드와 나란히 둔다.
        controller.newGame(kind: .klondike)
        let treasureHunt = TreasureHunt.make(day: today, kind: .klondike,
                                             options: controller.game.options)
        clear(controller.game)
        put(controller.game, .tableau, 0,
            treasureHunt.keys.map { card($0.rank, $0.suit) })
        put(controller.game, .tableau, 1,
            [card(.ace, .hearts), card(.king, .clubs), card(.seven, .diamonds)])
        put(controller.game, .foundation, 0, [card(.ace, .spades)])
        controller.bump()
        emit("daily-treasure-ko",
             RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        emit("daily-calendar-ko",
             DailyCalendarView(controller: controller,
                               selectedDay: .constant(today),
                               isPresented: .constant(true))
                .environment(\.colorScheme, .light)
                .background(Color.white)
                .frame(width: 340))
        emit("starclub-ko", StarClubView(controller: controller))

        // 컬렉션 진행 데이터(게임별 3판, 혼합 2판) + 미해결 표본.
        var collections = CollectionState()
        for (position, collection) in CollectionCatalog.gameCollections.enumerated() {
            for index in 0..<3 {
                let stars = 1 + (position + index) % 3
                collections.record(challengeID: collection.challenges[index].id,
                                   result: DailyResult(outcome: .won, score: 900,
                                                       time: 180, moves: 45,
                                                       met: (0..<3).map { $0 < stars }))
            }
            if position == 0 {
                collections.record(challengeID: collection.challenges[3].id,
                                   result: DailyResult(outcome: .lost, score: 120,
                                                       time: 240, moves: 70,
                                                       met: [false, false, false]))
            } else if position == 1 {
                collections.record(challengeID: collection.challenges[3].id,
                                   result: DailyResult(outcome: .won, score: 810,
                                                       time: 260, moves: 66,
                                                       met: [true, false, false]))
            }
        }
        for (position, collection) in CollectionCatalog.mixedCollections.prefix(3).enumerated() {
            for index in 0..<2 {
                let stars = 1 + (position + index) % 3
                collections.record(challengeID: collection.challenges[index].id,
                                   result: DailyResult(outcome: .won, score: 750,
                                                       time: 210, moves: 52,
                                                       met: (0..<3).map { $0 < stars }))
            }
            if position == 0 {
                collections.record(challengeID: collection.challenges[2].id,
                                   result: DailyResult(outcome: .lost, score: 90,
                                                       time: 200, moves: 60,
                                                       met: [false, false, false]))
            }
        }
        controller.restoreProgress(stats: stats, daily: daily,
                                   collections: collections, achievements: achievements)

        emit("collections-ko", CollectionsView(controller: controller)
                .environment(\.snapshotRender, true))
        if let detail = CollectionCatalog.collection(id: "game.klondike") {
            emit("collection-detail-ko",
                 CollectionDetailView(controller: controller,
                                      collection: detail,
                                      onBack: {}, onClose: {})
                    .frame(width: 920, height: 720)
                    .background(Color(nsColor: .windowBackgroundColor)))
        }

        controller.settings.language = .en
        emit("daily-en", DailyView(controller: controller)
                .environment(\.snapshotRender, true))
        emit("daily-calendar-en",
             DailyCalendarView(controller: controller,
                               selectedDay: .constant(today),
                               isPresented: .constant(true))
                .environment(\.colorScheme, .light)
                .background(Color.white)
                .frame(width: 340))
        emit("starclub-en", StarClubView(controller: controller))
        emit("collections-en", CollectionsView(controller: controller)
                .environment(\.snapshotRender, true))

        // v0.6·v0.7 여정 화면 표본.
        controller.settings.language = .ko
        var weekly = WeeklyState()
        let weekStart = WeekClock.start(day: today)
        for index in 0..<2 {
            _ = weekly.record(weekStart: weekStart, stage: index,
                              result: DailyResult(outcome: .won, score: 900,
                                                  time: 240, moves: 60,
                                                  met: [true, true, index == 0]))
        }
        var season = SeasonState()
        _ = season.claim(month: DailyClock.startOfMonth(today), tier: 0)
        var album = AlbumState()
        for _ in 0..<31 { _ = album.unlockNext() }
        var puzzles = PuzzleState()
        puzzles.record(puzzleID: "puzzle.klondike#0",
                       result: DailyResult(outcome: .won, score: 520, time: 210,
                                           moves: 92, met: [true, true, true]))
        puzzles.record(puzzleID: "puzzle.freeCell#0",
                       result: DailyResult(outcome: .won, score: 500, time: 240,
                                           moves: 96, met: [true, false, true]))
        puzzles.record(puzzleID: "puzzle.spider#0",
                       result: DailyResult(outcome: .lost, score: 210, time: 300,
                                           moves: 120, met: [false, false, false]))
        controller.restoreProgress(stats: stats, daily: daily,
                                   collections: collections, achievements: achievements,
                                   weekly: weekly, season: season,
                                   album: album, puzzles: puzzles)
        for tab in JourneyTab.allCases where tab != .retry {
            emit("journey-\(tab.rawValue)-ko",
                 JourneyView(controller: controller, tab: .constant(tab))
                    .environment(\.snapshotRender, true))
        }

        // 재도전 표본: 이번 주 원정대를 실패 상태로 만들고 목록을 그린다.
        _ = weekly.record(weekStart: weekStart, stage: 2,
                          result: DailyResult(outcome: .lost, score: 300,
                                              time: 320, moves: 90,
                                              met: [true, false, false]))
        _ = weekly.record(weekStart: weekStart, stage: 2,
                          result: DailyResult(outcome: .lost, score: 240,
                                              time: 340, moves: 96,
                                              met: [true, false, false]))
        controller.restoreProgress(stats: stats, daily: daily,
                                   collections: collections, achievements: achievements,
                                   weekly: weekly, season: season,
                                   album: album, puzzles: puzzles)
        emit("journey-retry-ko",
             JourneyView(controller: controller, tab: .constant(.retry))
                .environment(\.snapshotRender, true))
        controller.settings.language = .en
        emit("journey-retry-en",
             JourneyView(controller: controller, tab: .constant(.retry))
                .environment(\.snapshotRender, true))
        emit("journey-weekly-en",
             JourneyView(controller: controller, tab: .constant(.weekly))
                .environment(\.snapshotRender, true))
        controller.settings.language = .ko

        // 진행 중 도전 배너.
        controller.settings.language = .ko
        controller.settings.table = "green"
        controller.settings.back = "lattice"
        controller.startDaily(kind: .freeCell, day: DailyClock.offset(today, by: -15))
        emit("banner-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        // 도전 결과 패널(별 3개 중 달성한 만큼 표시).
        controller.startDaily(kind: .klondike, day: DailyClock.offset(today, by: -16))
        clear(controller.game)
        for (position, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, position,
                Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        emit("challenge-win-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        controller.settings.language = .en
        controller.newGame(kind: .klondike)
        emit("klondike-en", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        // 난이도 선택 상자 표본: 스파이더 4무늬(전문가)가 체크된 상태.
        controller.settings.language = .ko
        controller.newGame(kind: .spider, options: GameOptions(spiderSuits: 4))
        emit("difficulty-picker-ko",
             DifficultyPickerView(controller: controller,
                                  variants: controller.difficultyVariants,
                                  onPick: { _ in })
                .padding(10)
                .background(Color(nsColor: .windowBackgroundColor)))

        emit("cards-ko", CardSheetProbe())

        print("PNG \(index - 1)장 → \(dir.path)")
        return 0
    }

    static func bench() -> Int32 {
        let temp = NSTemporaryDirectory() + "ms-solitaire-bench-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        setenv("MS_SOLITAIRE_DATA_DIR", temp, 1)
        setenv("MS_SOLITAIRE_DISABLE_SOUND", "1", 1)
        GameController.dataDirectoryOverride = URL(fileURLWithPath: temp, isDirectory: true)
        defer {
            GameController.dataDirectoryOverride = nil
            unsetenv("MS_SOLITAIRE_DATA_DIR")
            unsetenv("MS_SOLITAIRE_DISABLE_SOUND")
            try? FileManager.default.removeItem(atPath: temp)
        }

        let controller = GameController()
        controller.newGame(kind: .spider)
        let count = controller.game.piles.reduce(0) { $0 + $1.cards.count }

        let layoutLoops = 200
        var start = CACurrentMediaTime()
        for _ in 0..<layoutLoops {
            _ = BoardLayout.make(game: controller.game, kind: .spider)
        }
        let layoutMs = (CACurrentMediaTime() - start) * 1_000 / Double(layoutLoops)

        // ImageRenderer는 같은 content를 캐시하므로, 매 회 새 렌더러와 미세하게 다른
        // content를 만들어 실제 래스터화 비용을 측정한다.
        func measure<V: View>(_ view: (Int) -> V, loops: Int) -> Double {
            let warmup = ImageRenderer(content: view(-1))
            warmup.scale = 1
            _ = warmup.cgImage
            let begin = CACurrentMediaTime()
            for i in 0..<loops {
                let renderer = ImageRenderer(content: view(i))
                renderer.scale = 1
                _ = renderer.cgImage
            }
            return (CACurrentMediaTime() - begin) * 1_000 / Double(loops)
        }

        let boardMs = measure({ i in
            BoardView(controller: controller)
                .frame(width: BoardLayout.designWidth, height: BoardLayout.designHeight)
                .offset(x: CGFloat(i % 2) * 0.01)
        }, loops: 20)
        let rootMs = measure({ i in
            RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH)
                .offset(x: CGFloat(i % 2) * 0.01)
        }, loops: 10)

        let snapshot = controller.game.snapshot()
        let encodeLoops = 100
        start = CACurrentMediaTime()
        for _ in 0..<encodeLoops {
            _ = try? JSONEncoder().encode(snapshot)
        }
        let encodeMs = (CACurrentMediaTime() - start) * 1_000 / Double(encodeLoops)

        // 재도전 목록은 최근 기록이 아무리 많아도 오늘 것만 훑는다.
        var retryDaily = DailyState()
        let benchToday = DailyClock.todayKey()
        for offset in 0..<60 {
            let day = DailyClock.offset(benchToday, by: -offset)
            for kind in GameKind.allCases {
                retryDaily.recordDaily(
                    day: day, kind: kind,
                    result: DailyResult(outcome: .lost, score: 100, time: 60,
                                        moves: 20, met: [false, false, false]))
            }
        }
        let retryLoops = 100
        start = CACurrentMediaTime()
        for _ in 0..<retryLoops {
            _ = RetryCatalog.items(daily: retryDaily,
                                   collections: CollectionState(),
                                   puzzles: PuzzleState(),
                                   weeklyRun: nil,
                                   weekStart: WeekClock.start(day: benchToday),
                                   today: benchToday)
        }
        let retryMs = (CACurrentMediaTime() - start) * 1_000 / Double(retryLoops)

        print(String(format: "BENCH spider %d장 · layout %.2f ms · board %.2f ms · root %.2f ms · encode %.2f ms · retry %.2f ms",
                     count, layoutMs, boardMs, rootMs, encodeMs, retryMs))
        return 0
    }

    private static func write<V: View>(view: V, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else {
            print("렌더 실패: \(url.lastPathComponent)")
            return
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }

    static func run() -> Int32 {
        let temp = NSTemporaryDirectory() + "ms-solitaire-selftest-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        setenv("MS_SOLITAIRE_DATA_DIR", temp, 1)
        setenv("MS_SOLITAIRE_DISABLE_SOUND", "1", 1)
        GameController.dataDirectoryOverride = URL(fileURLWithPath: temp, isDirectory: true)
        defer {
            GameController.dataDirectoryOverride = nil
            unsetenv("MS_SOLITAIRE_DATA_DIR")
            unsetenv("MS_SOLITAIRE_DISABLE_SOUND")
            try? FileManager.default.removeItem(atPath: temp)
        }

        print("MS-Solitaire — 자체 검사 시작")
        checkLocalization()
        checkSettings()
        checkGameDifficulty()
        checkSound()
        checkLayouts()
        checkSheetSizing()
        checkHitTest()
        checkFactory()
        checkKlondike()
        checkFreeCell()
        checkSpider()
        checkPyramid()
        checkTriPeaks()
        checkGolf()
        checkYukon()
        checkMotion()
        checkUndo()
        checkLossUndo()
        checkSaveRestore()
        checkConfirmFlow()
        checkDifficultySwitch()
        checkWinFlow()
        checkStatsModel()
        checkChallenges()
        checkStarClub()
        checkAchievements()
        checkDailyFlow()
        checkDailyWin()
        checkDailyCalendar()
        checkDailyExtras()
        checkRetry()
        checkCollections()
        checkCollectionFlow()
        checkCollectionPersistence()
        checkWeekly()
        checkSeason()
        checkAlbum()
        checkPuzzles()
        checkRanks()
        checkJourneyFlow()
        checkClimbFlow()
        checkChallengePersistence()
        checkAutoPlay()
        checkRestart()
        checkClock()
        checkCardArt()
        checkCardBackBitmap()
        checkRender()

        print("")
        if failures.isEmpty {
            print("검사 \(passed)/\(passed) 통과")
            return 0
        }
        for line in failures { print("실패: \(line)") }
        print("검사 \(passed)/\(passed + failed) 통과 · 실패 \(failed)")
        return 1
    }

    // MARK: 도우미

    private static func expect(_ condition: Bool, _ name: String, _ detail: String = "") {
        if condition {
            passed += 1
            print("  · \(name)")
        } else {
            failed += 1
            failures.append("\(name) \(detail)")
            print("  × \(name) \(detail)")
        }
    }

    private static func clear(_ game: BaseGame) {
        for i in game.piles.indices {
            game.piles[i].cards.removeAll()
        }
    }

    private static func put(_ game: BaseGame, _ kind: PileKind, _ index: Int, _ cards: [Card]) {
        game.setCards(PileID(kind, index), cards)
    }

    private static func card(_ rank: Rank, _ suit: Suit, up: Bool = true) -> Card {
        Card(id: rank.rawValue * 4 + suit.rawValue, suit: suit, rank: rank, isFaceUp: up)
    }

    // MARK: 카드 그림 검사용

    /// 카드 앞면 하나를 확대해 그리는 검사용 뷰. 실제 `drawCardFace`를 그대로 쓴다.
    struct CardFaceProbe: View {
        let rank: Rank
        let suit: Suit
        let scale: CGFloat

        var body: some View {
            Canvas { context, _ in
                var ctx = context
                ctx.scaleBy(x: scale, y: scale)
                drawCardFace(&ctx, card: Card(id: 0, suit: suit, rank: rank),
                             rect: CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH))
            }
            .frame(width: Metrics.cardW * scale, height: Metrics.cardH * scale)
            .background(Color.white)
        }
    }

    /// 1~10 핍 배치를 한 장에 모아 겹침·이음매를 눈으로 확인하는 표본.
    struct CardSheetProbe: View {
        var body: some View {
            VStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(1...10, id: \.self) { value in
                            CardFaceProbe(rank: Rank(rawValue: value)!,
                                          suit: row == 0 ? .spades : .hearts,
                                          scale: 1)
                        }
                    }
                }
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// 무늬 하나만 확대해 그리는 검사용 뷰(핍 크기별 이음매 확인).
    struct SuitProbe: View {
        let suit: Suit
        let size: CGFloat
        let scale: CGFloat

        var body: some View {
            Canvas { context, _ in
                var ctx = context
                ctx.scaleBy(x: scale, y: scale)
                drawSuit(&ctx, suit: suit, cx: size, cy: size, size: size, color: .black)
            }
            .frame(width: size * 2 * scale, height: size * 2 * scale)
            .background(Color.white)
        }
    }

    /// CGImage를 위→아래 순서의 회색 픽셀로 읽는다.
    private static func grayPixels(_ image: CGImage) -> (w: Int, h: Int, data: [UInt8])? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var data = [UInt8](repeating: 255, count: w * h)
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h,
                                      bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            // 투명 배경 이미지를 회색 문맥에 그리면 바깥이 검게 남아 카드와 붙는다.
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // CGBitmapContext의 메모리는 위→아래 순서다(좌표계만 아래→위). 그대로 그린다.
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? (w, h, data) : nil
    }

    /// 영역 안의 어두운 픽셀 덩어리(4방향 연결) 수와 각 덩어리의 x 범위.
    private static func darkBlobs(_ px: (w: Int, h: Int, data: [UInt8]),
                                  x0: Int, y0: Int, x1: Int, y1: Int)
        -> [(minX: Int, maxX: Int, minY: Int, maxY: Int, count: Int)] {
        let w = px.w
        let width = max(0, x1 - x0), height = max(0, y1 - y0)
        guard width > 0, height > 0 else { return [] }
        var seen = [Bool](repeating: false, count: width * height)
        func dark(_ x: Int, _ y: Int) -> Bool {
            guard x >= x0, x < x1, y >= y0, y < y1 else { return false }
            return px.data[y * w + x] < 100
        }
        var blobs: [(Int, Int, Int, Int, Int)] = []
        for y in 0..<height {
            for x in 0..<width where dark(x0 + x, y0 + y) && !seen[y * width + x] {
                var stack = [(x, y)]
                seen[y * width + x] = true
                var minX = x, maxX = x, minY = y, maxY = y, count = 0
                while let (cx, cy) = stack.popLast() {
                    count += 1
                    minX = min(minX, cx); maxX = max(maxX, cx)
                    minY = min(minY, cy); maxY = max(maxY, cy)
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let nx = cx + dx, ny = cy + dy
                        if dark(x0 + nx, y0 + ny) && !seen[ny * width + nx] {
                            seen[ny * width + nx] = true
                            stack.append((nx, ny))
                        }
                    }
                }
                if count > 20 { blobs.append((minX, maxX, minY, maxY, count)) }
            }
        }
        return blobs.map { (minX: x0 + $0.0, maxX: x0 + $0.1,
                            minY: y0 + $0.2, maxY: y0 + $0.3, count: $0.4) }
    }

    // MARK: 검사

    private static func checkLocalization() {
        let en = L10n.shared.table("en")
        let ko = L10n.shared.table("ko")
        expect(en.count > 100, "영어 문자열 로드", "\(en.count)개")
        expect(ko.count > 100, "한국어 문자열 로드", "\(ko.count)개")
        let enKeys = Set(en.keys)
        let koKeys = Set(ko.keys)
        expect(enKeys == koKeys, "en/ko 키 일치",
               "en만 \(enKeys.subtracting(koKeys).sorted()) / ko만 \(koKeys.subtracting(enKeys).sorted())")

        var missing: [String] = []
        for key in en.keys where ko[key] == nil || ko[key]!.isEmpty {
            missing.append(key)
        }
        expect(missing.isEmpty, "번역 누락 없음", missing.sorted().joined(separator: ","))

        let controller = GameController()
        controller.settings.language = .ko
        expect(L10n.shared.code == "ko", "한국어 전환")
        expect(L("action.new") == "새 게임", "한국어 문구", L("action.new"))
        controller.settings.language = .en
        expect(L10n.shared.code == "en", "영어 복귀")
        expect(L("action.new") == "New Game", "영어 문구", L("action.new"))
    }

    private static func checkSettings() {
        // v0.1.0 설정 파일(soundEnabled 키 없음)을 읽어도 기존 값이 살아 있어야 한다.
        let legacy = #"{"table":"blue","back":"rays","language":"ko","klondikeDraw":3,"spiderSuits":2}"#
        if let data = legacy.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(decoded.table == "blue", "기존 설정 테이블 유지", decoded.table)
            expect(decoded.back == "rays", "기존 설정 카드 뒷면 유지", decoded.back)
            expect(decoded.language == .ko, "기존 설정 언어 유지", decoded.language.rawValue)
            expect(decoded.klondikeDraw == 3 && decoded.spiderSuits == 2,
                   "기존 설정 난이도 유지")
            expect(decoded.soundEnabled, "효과음 기본 켜짐")
        } else {
            expect(false, "기존 설정 디코딩", legacy)
        }

        let controller = GameController()
        controller.settings.soundEnabled = false
        expect(!controller.settings.soundEnabled, "효과음 끄기")
        controller.settings.soundEnabled = true
        expect(controller.settings.soundEnabled, "효과음 켜기")
    }

    private static func checkGameDifficulty() {
        func tier(_ kind: GameKind, draw: Int = 1, suits: Int = 1) -> Int {
            GameDifficulty.tier(for: kind,
                                options: GameOptions(klondikeDraw: draw, spiderSuits: suits))
        }

        expect(tier(.klondike, draw: 1) == 1 && tier(.klondike, draw: 3) == 2,
               "클론다이크 1장 보통·3장 어려움")
        expect(tier(.freeCell) == 1, "프리셀 보통")
        expect(tier(.pyramid) == 1, "피라미드 보통")
        expect(tier(.triPeaks) == 0, "트라이픽스 쉬움")
        expect(tier(.golf) == 2, "골프 어려움")
        expect(tier(.spider, suits: 1) == 1 && tier(.spider, suits: 2) == 2
               && tier(.spider, suits: 4) == 3, "스파이더 무늬별 난이도")

        let all = GameKind.allCases.flatMap { kind -> [Int] in
            switch kind {
            case .klondike: return [1, 3].map { tier(kind, draw: $0) }
            case .spider: return [1, 2, 4].map { tier(kind, suits: $0) }
            default: return [tier(kind)]
            }
        }
        expect(all.allSatisfy { (0...3).contains($0) }, "게임 난이도 0~3")
        expect((0...3).allSatisfy {
            L(DifficultyScale.titleKey($0)) != DifficultyScale.titleKey($0)
        }, "게임 난이도 이름 번역")
    }

    private static func checkSound() {
        let effects: [SoundEffect] = [.select, .place, .draw, .deal, .undo,
                                      .invalid, .hint, .win, .lose]
        let available = effects.filter { SoundPlayer.shared.isAvailable($0) }
        expect(available.count == effects.count, "효과음 9종 WAV 준비",
               "\(available.count)/\(effects.count)")
    }

    private static func checkLayouts() {
        for kind in GameKind.allCases {
            let game = GameFactory.make(kind: kind, seed: 2026)
            let layout = BoardLayout.make(game: game, kind: kind)
            expect(!layout.cards.isEmpty, "\(kind.rawValue) 레이아웃 카드", "\(layout.cards.count)장")

            let bounds = CGRect(x: 0, y: 0,
                                width: BoardLayout.designWidth,
                                height: BoardLayout.designHeight)
            let outside = layout.cards.filter { !bounds.contains($0.rect.insetBy(dx: -0.5, dy: -0.5)) }
            expect(outside.isEmpty, "\(kind.rawValue) 카드가 판 안에 있음",
                   outside.prefix(2).map(\.pile.description).joined(separator: ","))

            expect(layout.stockRect != .zero || kind == .freeCell || kind == .yukon,
                   "\(kind.rawValue) 스톡 위치")

            if kind == .pyramid {
                let xs = layout.cards.filter { $0.pile.kind == .pyramid }.map(\.rect)
                let width = (xs.map(\.maxX).max() ?? 0) - (xs.map(\.minX).min() ?? 0)
                expect(width >= 780, "피라미드 가로로 넓게 펼침", "\(Int(width))")
                let bottom = layout.cards
                    .filter { $0.pile.kind == .pyramid && Pyramid.row(of: $0.pile.index) == 6 }
                    .sorted { $0.pile.index < $1.pile.index }
                let separated = zip(bottom, bottom.dropFirst())
                    .allSatisfy { $0.rect.maxX <= $1.rect.minX + 0.5 }
                expect(separated, "피라미드 아래 행 카드가 서로 겹치지 않음")
            }

            let expected: Int
            switch kind {
            case .klondike: expected = 28
            case .freeCell: expected = 52
            case .spider: expected = 54
            case .pyramid: expected = 29 // 28 + 앞면 스톡 맨 위 1장
            case .triPeaks: expected = 29 // 28 + 웨이스트 1장
            case .golf: expected = 37 // 35 + 스톡 맨 위 1장 + 웨이스트 1장
            case .yukon: expected = 52
            }
            expect(layout.cards.count == expected, "\(kind.rawValue) 표시 카드 수",
                   "\(layout.cards.count) / \(expected)")

            // 선택 테두리는 카드별이 아니라 런 전체를 한 번에 감싼다.
            if let last = layout.cards.last {
                expect(layout.selectionRect(pile: last.pile, index: last.index) == last.rect,
                       "\(kind.rawValue) 한 장 선택 테두리")
            }
            let piles = Dictionary(grouping: layout.cards, by: \.pile)
            if let (pile, spots) = piles.first(where: { $0.value.count >= 3 }) {
                let run = spots.sorted { $0.index < $1.index }
                let rect = layout.selectionRect(pile: pile, index: run[1].index)
                expect(rect == CGRect(x: run[1].rect.minX, y: run[1].rect.minY,
                                      width: run[1].rect.width,
                                      height: run.last!.rect.maxY - run[1].rect.minY),
                       "\(kind.rawValue) 런 선택 테두리가 카드마다가 아니라 한 번",
                       "\(rect.map { "\(Int($0.minY))~\(Int($0.maxY))" } ?? "nil")")
            }
        }
    }

    private static func checkSheetSizing() {
        expect(Metrics.sheetHeight(720, available: 900) == 720,
               "넉넉하면 원래 높이 유지")
        expect(Metrics.sheetHeight(720, available: 660) == 660,
               "창이 작으면 그만큼 줄임")
        expect(Metrics.sheetHeight(720, available: 400) == 480,
               "너무 작아지지 않게 최소 높이")
        expect(Metrics.sheetHeight(580, available: 900) == 580,
               "낮은 시트는 그대로")
        expect(Metrics.sheetHeight(740, available: 900) == 740,
               "도움말 시트도 화면에 들어가면 그대로")
        expect(Metrics.sheetHeight(740, available: 700) == 700,
               "도움말 시트는 창에 맞춰 줄임")
    }

    private static func checkHitTest() {
        let game = GameFactory.make(kind: .klondike, seed: 42)
        let layout = BoardLayout.make(game: game, kind: .klondike)
        let top = game.pile(PileID(.tableau, 6)).last!
        let spot = layout.spot(at: CGPoint(x: layout.cards.last!.rect.midX,
                                           y: layout.cards.last!.rect.midY))
        expect(spot?.card.id == top.id, "히트테스트 최상단 카드")
        expect(layout.pile(at: layout.stockRect.origin) == nil ||
               layout.pile(at: layout.stockRect.origin) == PileID(.stock, 0),
               "스톡 히트")
    }

    private static func checkFactory() {
        let counts: [GameKind: Int] = [
            .klondike: 52, .freeCell: 52, .spider: 104, .pyramid: 52, .triPeaks: 52,
            .golf: 52, .yukon: 52,
        ]
        for kind in GameKind.allCases {
            let game = GameFactory.make(kind: kind, seed: 7)
            let total = game.piles.reduce(0) { $0 + $1.cards.count }
            expect(total == counts[kind], "\(kind.rawValue) 카드 \(counts[kind]!)장", "\(total)")
        }
    }

    private static func checkKlondike() {
        let controller = GameController()
        // 자동 올리기가 켜져 있으면 뽑은 A·2가 곧바로 파운데이션으로 가
        // 웨이스트 장수가 시드에 따라 달라진다. 이 검사는 손패 이동만 본다.
        controller.settings.autoMoveEnabled = false
        controller.settings.autoFinishEnabled = false
        controller.newGame(kind: .klondike)
        let stock = PileID(.stock, 0)
        let waste = PileID(.waste, 0)
        controller.tapStock()
        expect(controller.game.pile(stock).count == 23, "클론다이크 스톡 1장 넘김",
               "\(controller.game.pile(stock).count)")
        expect(controller.game.pile(waste).count == 1, "클론다이크 웨이스트 1장",
               "\(controller.game.pile(waste).count)")
        var layout = BoardLayout.make(game: controller.game, kind: .klondike)
        expect(layout.cards.filter { $0.pile == waste }.count == 1,
               "1장 모드는 웨이스트 1장만 표시")

        controller.game.options.klondikeDraw = 3
        controller.tapStock()
        controller.bump()
        layout = BoardLayout.make(game: controller.game, kind: .klondike)
        let shown = layout.cards.filter { $0.pile == waste }.sorted { $0.index < $1.index }
        let gaps = zip(shown, shown.dropFirst()).map { $1.rect.minX - $0.rect.minX }
        expect(shown.count == 3, "3장 모드는 웨이스트 3장 표시", "\(shown.count)")
        expect(gaps.allSatisfy { abs($0 - 20) < 0.5 },
               "웨이스트 간격이 일정함", gaps.map { "\(Int($0))" }.joined(separator: ","))

        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.seven, .hearts)])
        put(controller.game, .tableau, 1, [card(.eight, .spades)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.tableau, 1), index: 1)
        expect(controller.game.pile(PileID(.tableau, 1)).count == 2, "클론다이크 7♥ → 8♠")
        expect(controller.canUndo, "클론다이크 실행 취소 가능")
        controller.undo()
        expect(controller.game.pile(PileID(.tableau, 1)).count == 1, "클론다이크 실행 취소 복원")
    }

    private static func checkFreeCell() {
        let controller = GameController()
        controller.newGame(kind: .freeCell)
        clear(controller.game)
        put(controller.game, .tableau, 0,
            [card(.nine, .spades), card(.eight, .hearts), card(.seven, .clubs)])
        put(controller.game, .tableau, 1, [card(.ten, .diamonds)])
        for i in 2..<8 { put(controller.game, .tableau, i, [card(.ace, .spades)]) }
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        expect(controller.game.pile(PileID(.tableau, 1)).count == 4, "프리셀 슈퍼무브 3장")
    }

    private static func checkSpider() {
        let controller = GameController()
        controller.newGame(kind: .spider)
        let stock = PileID(.stock, 0)
        let before = controller.game.pile(stock).count
        controller.tapStock()
        expect(controller.game.pile(stock).count == before - 10, "스파이더 스톡 10장 배분")
        controller.undo()
        expect(controller.game.pile(stock).count == before, "스파이더 스톡 되돌리기")

        // 스톡이 잠겨도 탁자 이동이 남아 있으면 패배가 아니다(MS Solitaire Collection 동작).
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.king, .hearts)])
        put(controller.game, .tableau, 1, [card(.queen, .hearts)])
        put(controller.game, .stock, 0, [card(.two, .clubs, up: false)])
        controller.game.refreshStatus()
        expect(controller.game.status == .playing,
               "스파이더: 스톡 잠김+탁자 이동 있음 → 패배 아님")
        expect(controller.game.hint()?.action == .move,
               "스파이더: 이동이 남아 있으면 힌트 제공")
    }

    private static func checkPyramid() {
        let controller = GameController()
        controller.newGame(kind: .pyramid)
        clear(controller.game)
        put(controller.game, .pyramid, 0, [card(.ace, .diamonds)])
        put(controller.game, .pyramid, 21, [card(.six, .hearts)])
        put(controller.game, .pyramid, 22, [card(.seven, .spades)])
        controller.bump()
        controller.tap(pile: PileID(.pyramid, 21), index: 0)
        controller.tap(pile: PileID(.pyramid, 22), index: 0)
        expect(controller.game.pile(PileID(.pyramid, 21)).isEmpty, "피라미드 6+7 제거")
        expect(controller.score == 30, "피라미드 점수 30", "\(controller.score)")

        // MS처럼 스톡 맨 위끼리도 짝지을 수 있고, 앞면으로 보인다.
        controller.newGame(kind: .pyramid)
        clear(controller.game)
        put(controller.game, .stock, 0, [card(.six, .clubs)])
        put(controller.game, .waste, 0, [card(.seven, .spades)])
        controller.bump()
        let layout = BoardLayout.make(game: controller.game, kind: .pyramid)
        expect(layout.cards.contains { $0.pile.kind == .stock && $0.card.isFaceUp },
               "피라미드 스톡 맨 위 앞면 표시")
        controller.tap(pile: PileID(.waste, 0), index: 0)
        controller.tapStock()
        expect(controller.game.pile(PileID(.stock, 0)).isEmpty
               && controller.game.pile(PileID(.waste, 0)).isEmpty,
               "피라미드 스톡+웨이스트 짝 제거")
        expect(controller.score == 5, "피라미드 스톡 짝 점수 5", "\(controller.score)")
    }

    private static func checkTriPeaks() {
        let controller = GameController()
        controller.newGame(kind: .triPeaks)
        clear(controller.game)
        put(controller.game, .peak, 18, [card(.six, .spades)])
        put(controller.game, .peak, 20, [card(.two, .hearts)])
        put(controller.game, .waste, 0, [card(.five, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.peak, 18), index: 0)
        expect(controller.game.pile(PileID(.peak, 18)).isEmpty, "트라이픽스 6 제거")
        expect(controller.score == 1, "트라이픽스 연속 점수 1", "\(controller.score)")
    }

    private static func checkGolf() {
        let controller = GameController()
        controller.newGame(kind: .golf)
        expect(controller.game.pile(PileID(.stock, 0)).count == 16, "골프 스톡 16장")
        expect(controller.game.pile(PileID(.waste, 0)).count == 1, "골프 웨이스트 시작 1장")
        expect((0..<Golf.columns).allSatisfy {
            controller.game.pile(PileID(.tableau, $0)).count == Golf.columnHeight
        }, "골프 7열 5장")

        let before = controller.game.pile(PileID(.stock, 0)).count
        controller.tapStock()
        expect(controller.game.pile(PileID(.stock, 0)).count == before - 1, "골프 스톡 1장 넘기기")

        // 웨이스트와 한 끗 차이면 걷어내고, 아니면 그대로 둔다.
        clear(controller.game)
        put(controller.game, .waste, 0, [card(.five, .hearts)])
        put(controller.game, .tableau, 0, [card(.four, .spades)])
        put(controller.game, .tableau, 1, [card(.seven, .clubs)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.waste, 0), index: 0)
        expect(controller.game.pile(PileID(.tableau, 0)).isEmpty, "골프 4를 5 위로")
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.tap(pile: PileID(.waste, 0), index: 0)
        expect(!controller.game.pile(PileID(.tableau, 1)).isEmpty, "골프 7은 4 위로 못 감")

        // 마지막 카드를 걷어내면 클리어(+100).
        controller.newGame(kind: .golf)
        clear(controller.game)
        put(controller.game, .waste, 0, [card(.king, .hearts)])
        put(controller.game, .tableau, 0, [card(.queen, .clubs)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.waste, 0), index: 0)
        expect(controller.game.status == .won, "골프 클리어 승리")
        expect(controller.score == 105, "골프 클리어 점수 105", "\(controller.score)")

        // 스톡이 비고 걷어낼 카드가 없으면 패배.
        controller.newGame(kind: .golf)
        clear(controller.game)
        put(controller.game, .waste, 0, [card(.five, .hearts)])
        put(controller.game, .tableau, 0, [card(.seven, .clubs)])
        controller.game.refreshStatus()
        expect(controller.game.status == .lost, "골프 막힘 패배")
    }

    private static func checkYukon() {
        let controller = GameController()
        controller.newGame(kind: .yukon)
        let total = controller.game.piles.reduce(0) { $0 + $1.cards.count }
        expect(total == 52, "유콘 52장", "\(total)")
        expect(controller.game.pile(PileID(.tableau, 0)).count == 1, "유콘 1열 1장")
        expect(controller.game.pile(PileID(.tableau, 6)).count == 11, "유콘 7열 11장")
        expect(controller.game.pile(PileID(.tableau, 6)).filter { !$0.isFaceUp }.count == 6,
               "유콘 7열 뒷면 6장")

        // 앞면 카드와 위 카드를 한 끗 높고 반대색인 카드 위로 옮긴다.
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.nine, .hearts), card(.eight, .spades)])
        put(controller.game, .tableau, 1, [card(.ten, .clubs)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        expect(controller.game.pile(PileID(.tableau, 1)).count == 3, "유콘 묶음 이동")
        expect(controller.game.pile(PileID(.tableau, 0)).isEmpty, "유콘 원래 열 비움")

        // 소스에 뒷면 카드가 남으면 자동으로 뒤집는다.
        clear(controller.game)
        put(controller.game, .tableau, 0,
            [card(.seven, .diamonds, up: false), card(.nine, .hearts), card(.eight, .spades)])
        put(controller.game, .tableau, 1, [card(.ten, .clubs)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 1)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        expect(controller.game.pile(PileID(.tableau, 0)).last?.isFaceUp == true,
               "유콘 소스 뒷면 자동 뒤집기")

        // 에이스는 더블탭으로 기초에 올라간다.
        controller.newGame(kind: .yukon)
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.ace, .hearts)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.pile(PileID(.foundation, 0)).count == 1, "유콘 에이스 자동 기초")
        expect(controller.score == 10, "유콘 기초 점수 10", "\(controller.score)")

        // 네 기초가 A→K로 차면 승리.
        clear(controller.game)
        for (i, suit) in Suit.allCases.enumerated() {
            put(controller.game, .foundation, i,
                Rank.allCases.map { card($0, suit) })
        }
        controller.game.refreshStatus()
        expect(controller.game.status == .won, "유콘 기초 완성 승리")
    }

    private static func checkMotion() {
        func live(_ game: BaseGame) -> Set<Int> {
            Set(game.piles.flatMap { $0.cards.map(\.id) })
        }

        // 1) 클론다이크: 웨이스트 맨 위를 치우면 뒤 카드는 제자리에서 바로 보인다.
        let klondike = Klondike(seed: 7, options: GameOptions(klondikeDraw: 1))
        clear(klondike)
        put(klondike, .waste, 0, [card(.nine, .hearts), card(.queen, .clubs)])
        put(klondike, .tableau, 3, [card(.king, .diamonds)])
        put(klondike, .stock, 0, [card(.five, .spades, up: false)])
        let kOld = BoardLayout.make(game: klondike, kind: .klondike)
        _ = klondike.performMove(from: PileID(.waste, 0), at: 1, to: PileID(.tableau, 3))
        let kNew = BoardLayout.make(game: klondike, kind: .klondike)
        let kPlan = MotionItem.plan(old: kOld, new: kNew, kind: .klondike,
                                    liveIDs: live(klondike))
        expect(!kPlan.contains { $0.card.rank == .nine && $0.kind == .move },
               "클론다이크: 드러난 카드는 스톡에서 날아오지 않음")
        expect(kPlan.contains { $0.card.rank == .queen && $0.kind == .move },
               "클론다이크: 옮긴 카드는 이동 애니메이션")

        // 2) 스톡에서 새로 넘긴 카드는 스톡 위치에서 출발해야 한다(정상 동작 보존).
        let dealer = Klondike(seed: 11, options: GameOptions(klondikeDraw: 3))
        clear(dealer)
        put(dealer, .stock, 0,
            [card(.five, .spades, up: false), card(.six, .spades, up: false),
             card(.seven, .spades, up: false)])
        put(dealer, .waste, 0, [card(.nine, .hearts)])
        let dOld = BoardLayout.make(game: dealer, kind: .klondike)
        dealer.drawFromStock()
        let dNew = BoardLayout.make(game: dealer, kind: .klondike)
        let dPlan = MotionItem.plan(old: dOld, new: dNew, kind: .klondike,
                                    liveIDs: live(dealer))
        expect(dPlan.filter { $0.kind == .move && $0.from == dOld.stockRect }.count == 3,
               "클론다이크: 넘긴 3장은 스톡 위치에서 출발")
        expect(!dPlan.contains { $0.card.rank == .nine && $0.kind == .remove },
               "클론다이크: 가려졌을 뿐인 카드는 페이드하지 않음")

        // 3) 피라미드: 웨이스트 K 를 치우면 뒤 J 는 제자리에서 바로 보인다.
        let pyramid = Pyramid(seed: 3, options: GameOptions())
        clear(pyramid)
        put(pyramid, .waste, 0, [card(.jack, .hearts), card(.king, .hearts)])
        put(pyramid, .stock, 0, [card(.eight, .spades), card(.four, .clubs)])
        put(pyramid, .pyramid, 0, [card(.six, .diamonds)])
        let pOld = BoardLayout.make(game: pyramid, kind: .pyramid)
        _ = pyramid.removePair(PileID(.waste, 0), nil)
        let pNew = BoardLayout.make(game: pyramid, kind: .pyramid)
        let pPlan = MotionItem.plan(old: pOld, new: pNew, kind: .pyramid,
                                    liveIDs: live(pyramid))
        expect(!pPlan.contains { $0.card.rank == .jack },
               "피라미드: 드러난 J 는 애니메이션 없음")
        expect(pPlan.contains { $0.card.rank == .king && $0.kind == .remove },
               "피라미드: 치운 K 는 축소·페이드")

        // 4) 피라미드: 스톡 맨 위 K 를 치우면 다음 카드는 제자리에서 나타난다.
        let stockPyramid = Pyramid(seed: 5, options: GameOptions())
        clear(stockPyramid)
        put(stockPyramid, .stock, 0, [card(.four, .clubs), card(.king, .spades)])
        put(stockPyramid, .pyramid, 0, [card(.six, .diamonds)])
        let sOld = BoardLayout.make(game: stockPyramid, kind: .pyramid)
        _ = stockPyramid.removePair(PileID(.stock, 0), nil)
        let sNew = BoardLayout.make(game: stockPyramid, kind: .pyramid)
        let sPlan = MotionItem.plan(old: sOld, new: sNew, kind: .pyramid,
                                    liveIDs: live(stockPyramid))
        expect(!sPlan.contains { $0.card.rank == .four },
               "피라미드: 스톡 다음 카드는 제자리에서 나타남")

        // 5) 트라이픽스: 봉우리 카드를 웨이스트로 옮기면 이동 애니메이션만.
        let tri = TriPeaks(seed: 13, options: GameOptions())
        clear(tri)
        put(tri, .waste, 0, [card(.five, .clubs)])
        put(tri, .peak, 0, [card(.six, .diamonds)])
        let tOld = BoardLayout.make(game: tri, kind: .triPeaks)
        expect(tri.play(slot: 0), "트라이픽스: 6♦ 를 5♣ 위에 놓기")
        let tNew = BoardLayout.make(game: tri, kind: .triPeaks)
        let tPlan = MotionItem.plan(old: tOld, new: tNew, kind: .triPeaks,
                                    liveIDs: live(tri))
        expect(tPlan.contains { $0.card.rank == .six && $0.kind == .move },
               "트라이픽스: 놓은 카드는 봉우리 → 웨이스트 이동")
        expect(!tPlan.contains { $0.kind == .remove },
               "트라이픽스: 가려진 웨이스트 카드는 페이드하지 않음")

        // 6) 드래그로 놓은 카드는 놓은 자리에서 이어져야 한다.
        let dropOrigin = CGRect(x: 400, y: 300, width: Metrics.cardW, height: Metrics.cardH)
        let dragged = MotionItem.plan(old: kOld, new: kNew, kind: .klondike,
                                      origins: [card(.queen, .clubs).id: dropOrigin],
                                      liveIDs: live(klondike))
        expect(dragged.first { $0.card.rank == .queen }?.from == dropOrigin,
               "드래그로 놓은 카드는 놓은 자리에서 이어짐")
    }

    private static func checkUndo() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        let stock = PileID(.stock, 0)
        let before = controller.game.pile(stock).count
        controller.tapStock()
        controller.undo()
        controller.undo()
        expect(controller.game.pile(stock).count == before, "실행 취소 후 원상 복구")
        expect(!controller.canUndo, "더 취소할 것이 없음")
    }

    private static func checkLossUndo() {
        let controller = GameController()
        controller.newGame(kind: .pyramid)
        clear(controller.game)
        let a = PileID(.pyramid, 21)
        let b = PileID(.pyramid, 22)
        put(controller.game, .pyramid, 21, [card(.six, .hearts)])
        put(controller.game, .pyramid, 22, [card(.seven, .spades)])
        put(controller.game, .pyramid, 23, [card(.two, .clubs)])
        controller.bump()

        let before = controller.stats.stat(.pyramid)
        controller.tap(pile: a, index: 0)
        controller.tap(pile: b, index: 0)
        expect(controller.game.status == .lost, "피라미드 패배 판정")
        expect(controller.showLost, "패배 패널 표시")
        expect(controller.stats.stat(.pyramid).played == before.played,
               "패배는 패널을 닫을 때까지 기록하지 않음")
        expect(controller.canUndo, "패배 직후 실행 취소 가능")

        controller.undo()
        expect(controller.game.status == .playing, "실행 취소로 판 복귀")
        expect(!controller.showLost, "실행 취소 시 패배 패널 닫힘")
        expect(controller.game.pile(a).count == 1 && controller.game.pile(b).count == 1,
               "실행 취소로 카드 복원")
        expect(controller.stats.stat(.pyramid).played == before.played,
               "되돌린 패배는 전적에 남지 않음")

        controller.tap(pile: a, index: 0)
        controller.tap(pile: b, index: 0)
        expect(controller.game.status == .lost, "다시 패배 판정")
        controller.closeResultPanel()
        expect(controller.stats.stat(.pyramid).played == before.played + 1,
               "패널을 닫으면 패배 기록")
        expect(!controller.showLost, "패배 패널 닫힘")
        expect(!controller.canUndo, "확정된 패배는 실행 취소 불가")
    }

    private static func checkSaveRestore() {
        let controller = GameController()
        controller.newGame(kind: .freeCell)
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.ten, .clubs), card(.nine, .spades)])
        put(controller.game, .tableau, 1, [card(.ten, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 1)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.saveNow()

        let restored = GameController()
        expect(restored.kind == .freeCell, "저장된 게임 종류 복원", restored.kind.rawValue)
        expect(restored.game.pile(PileID(.tableau, 1)).count == 2, "저장된 판 복원",
               "\(restored.game.pile(PileID(.tableau, 1)).count)")

        // 감사로 시드가 바뀐 도전은 아직 둔 수가 없으면 새 시드로 다시 배분한다.
        let catalogID = "game.pyramid#3"
        guard let catalogSeed = CollectionCatalog.challenge(id: catalogID)?.challenge.seed,
              let saveURL = GameController.dataDirectoryOverride?
                  .appendingPathComponent("save.json") else {
            expect(false, "감사 시드 재배분 준비")
            return
        }
        controller.startCollectionChallenge(id: catalogID)
        controller.saveNow()
        if let data = try? Data(contentsOf: saveURL),
           var saved = try? JSONDecoder().decode(SavedGame.self, from: data) {
            saved.snapshot.seed = catalogSeed &+ 1
            if let encoded = try? JSONEncoder().encode(saved) {
                try? encoded.write(to: saveURL, options: [.atomic])
            }
            let redealt = GameController()
            expect(redealt.game.seed == catalogSeed, "감사 시드가 바뀐 판은 새로 배분",
                   "\(redealt.game.seed)")
            expect(redealt.activeChallenge?.id == catalogID, "다시 배분해도 도전 유지")
            redealt.newGame(kind: .klondike)
        } else {
            expect(false, "저장 파일 읽기")
        }
    }

    private static func checkConfirmFlow() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        controller.tapStock()
        expect(controller.hasProgress, "진행 중 판 인식")
        controller.requestNewGame(kind: .pyramid)
        expect(controller.showNewConfirm, "새 게임 확인 요청")
        expect(controller.pendingNewKind == .pyramid, "전환할 게임 기억")
        controller.cancelPendingNewGame()
        expect(controller.kind == .klondike, "취소하면 판 유지")
        controller.requestNewGame()
        expect(controller.showNewConfirm, "새 게임 확인(같은 게임)")
        controller.confirmPendingNewGame()
        expect(controller.kind == .klondike && !controller.showNewConfirm, "확인 후 새 판")
    }

    private static func checkDifficultySwitch() {
        let controller = GameController()
        controller.settings.klondikeDraw = 1
        controller.settings.spiderSuits = 1
        controller.newGame(kind: .klondike)

        // 진행이 없으면 확인 없이 바로 새 난이도로 시작한다.
        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 3))
        expect(!controller.showNewConfirm, "진행 없으면 난이도 확인 생략")
        expect(controller.game.options.klondikeDraw == 3, "난이도 메뉴로 3장 시작")
        expect(controller.settings.klondikeDraw == 3, "고른 난이도를 설정에 반영")
        expect(controller.settings.spiderSuits == 1, "다른 게임 설정은 그대로")

        // 이미 같은 난이도면 새 판을 만들지 않는다.
        let seed = controller.game.seed
        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 3))
        expect(!controller.showNewConfirm, "같은 난이도는 확인 없음")
        expect(controller.game.seed == seed, "같은 난이도는 새 판 없음")

        // 진행 중이면 확인을 받고, 취소하면 난이도가 유지된다.
        controller.tapStock()
        expect(controller.hasProgress, "난이도 변경 전 진행 중")
        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 1))
        expect(controller.showNewConfirm, "진행 중 난이도 변경 확인")
        expect(controller.pendingOptions?.klondikeDraw == 1, "바꿀 난이도 기억")
        controller.cancelPendingNewGame()
        expect(controller.game.options.klondikeDraw == 3, "취소하면 난이도 유지")

        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 1))
        controller.confirmPendingNewGame()
        expect(controller.game.options.klondikeDraw == 1, "확인 후 새 난이도")
        expect(controller.settings.klondikeDraw == 1, "확인 후 설정도 1장")

        controller.newGame(kind: .spider, options: GameOptions(spiderSuits: 4))
        expect(controller.game.options.spiderSuits == 4, "스파이더 4무늬 시작")
        expect(controller.settings.spiderSuits == 4, "스파이더 무늬 설정 반영")
        expect(controller.settings.klondikeDraw == 1, "클론다이크 설정 유지")

        // 배지에서 여는 난이도 목록은 변형이 둘 이상인 게임에만 여러 줄이다.
        expect(controller.difficultyVariants.count == 3, "스파이더 난이도 3종")
        controller.newGame(kind: .klondike)
        expect(controller.difficultyVariants.count == 2, "클론다이크 난이도 2종")
        controller.newGame(kind: .freeCell)
        expect(controller.difficultyVariants.count == 1, "프리셀 난이도 1종")
        expect(controller.difficultyVariants.allSatisfy { variant in
            L(variant.titleKey) != variant.titleKey
        }, "난이도 목록 이름 번역")

        // 도전 중에는 진행이 없어도 난이도 변경 전에 확인을 받고, 같은 난이도는 기권하지 않는다.
        let daily = GameController()
        let day = DailyClock.todayKey()
        daily.startDaily(kind: .klondike, day: day)
        expect(daily.activeChallenge != nil, "도전 시작")
        let challengeOptions = daily.game.options
        daily.requestNewGame(kind: .klondike, options: challengeOptions)
        expect(daily.activeChallenge != nil && !daily.showNewConfirm,
               "도전 중 같은 난이도는 기권하지 않음")
        let otherDraw = challengeOptions.klondikeDraw == 3 ? 1 : 3
        daily.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: otherDraw))
        expect(daily.showNewConfirm && daily.activeChallenge != nil,
               "도전 중 난이도 변경 확인")
        daily.cancelPendingNewGame()
        expect(daily.activeChallenge != nil, "도전 중 난이도 변경 취소")
    }

    private static func checkWinFlow() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        clear(controller.game)

        // 세 파운데이션은 완성, 마지막 파운데이션은 Q까지. 남은 K 하나만 올리면 승리.
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()

        let before = controller.stats.stat(.klondike)
        let beforeVariant = controller.stats.variantStat(.klondike,
                                                         options: controller.game.options)
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.status == .won, "클론다이크 승리 판정")
        expect(controller.showWin, "승리 패널 표시")
        expect(controller.stats.stat(.klondike).won == before.won + 1, "승리 전적 기록")
        expect(controller.stats.variantStat(.klondike,
                                            options: controller.game.options).won
                == beforeVariant.won + 1, "승리 난이도별 전적 기록")
    }

    private static func checkStatsModel() {
        let drawOne = GameOptions(klondikeDraw: 1)
        let drawThree = GameOptions(klondikeDraw: 3)
        var stats = Stats()
        stats.recordWin(.klondike, options: drawOne, score: 1200, time: 140)
        stats.recordWin(.klondike, options: drawThree, score: 900, time: 200)
        stats.recordLoss(.spider, options: GameOptions(spiderSuits: 4))
        expect(stats.stat(.klondike).played == 2, "전적 판 수")
        expect(stats.stat(.klondike).won == 2, "전적 승리 수")
        expect(stats.stat(.klondike).bestScore == 1200, "최고 점수")
        expect(stats.stat(.klondike).bestTime == 140, "최단 시간")
        expect(stats.stat(.spider).played == 1 && stats.stat(.spider).won == 0, "패배 기록")
        expect(abs(stats.stat(.klondike).winRate - 1.0) < 0.001, "승률")

        // 난이도·변형별 기록은 합계와 따로 쌓인다.
        let one = stats.variantStat(.klondike, options: drawOne)
        let three = stats.variantStat(.klondike, options: drawThree)
        expect(one.played == 1 && one.won == 1 && one.bestScore == 1200,
               "클론다이크 1장 난이도 기록")
        expect(three.played == 1 && three.won == 1 && three.bestScore == 900,
               "클론다이크 3장 난이도 기록")
        let expert = stats.variantStat(.spider, options: GameOptions(spiderSuits: 4))
        expect(expert.played == 1 && expert.won == 0, "스파이더 4무늬(전문가) 기록")
        expect(stats.variantPlayed == 3, "난이도별 합계")
        expect(stats.legacyPlayed == 0, "난이도 기록이 있으면 예전 기록 없음")
        expect(stats.legacyStat(.klondike) == nil, "난이도 기록이 모두 있으면 예전 행 없음")

        // 설정을 바꿔도 지난 기록은 그대로 남는다.
        expect(StatVariants.key(kind: .klondike, options: drawOne) == "klondike.1",
               "클론다이크 1장 키")
        expect(StatVariants.key(kind: .klondike, options: drawThree) == "klondike.3",
               "클론다이크 3장 키")
        expect(StatVariants.all(for: .spider).map(\.tier) == [1, 2, 3],
               "스파이더 난이도 3단계")
        expect(StatVariants.all(for: .klondike).map(\.tier) == [1, 2],
               "클론다이크 난이도 2단계")

        // v0.7.4 이전 stats.json에는 variants가 없다.
        let legacy = #"{"games":{"klondike":{"played":4,"won":3,"bestScore":900,"bestTime":80}}}"#
        if let decoded = try? JSONDecoder().decode(Stats.self, from: Data(legacy.utf8)) {
            expect(decoded.stat(.klondike).played == 4, "예전 통계 파일 읽기")
            expect(decoded.variants.isEmpty, "예전 통계 파일에 난이도 기록 없음")
            expect(decoded.legacyPlayed == 4, "예전 기록은 합계에만 포함")
            expect(decoded.legacyStat(.klondike)?.played == 4
                   && decoded.legacyStat(.klondike)?.won == 3,
                   "예전 기록 난이도 미상 행")

            // 예전 기록이 있는 파일에 새 판을 더하면 합계만 늘고, 예전 기록은 그대로 남는다.
            var migrated = decoded
            migrated.recordWin(.klondike, options: drawThree, score: 700, time: 70)
            expect(migrated.stat(.klondike).played == 5, "예전 기록+새 판 합계")
            expect(migrated.legacyStat(.klondike)?.played == 4, "새 판을 더해도 예전 기록 유지")
            expect(migrated.variantStat(.klondike, options: drawThree).won == 1,
                   "새 판은 3장 난이도에 기록")
        } else {
            expect(false, "예전 통계 파일 디코드")
        }

        // 새 형식은 그대로 다시 읽힌다.
        if let data = try? JSONEncoder().encode(stats),
           let back = try? JSONDecoder().decode(Stats.self, from: data) {
            expect(back == stats, "난이도별 통계 저장·복원")
        } else {
            expect(false, "난이도별 통계 인코딩")
        }
    }

    // MARK: v0.3 도전·별 클럽

    private static func result(stars: Int, outcome: DailyOutcome = .won) -> DailyResult {
        DailyResult(outcome: outcome, score: 800, time: 120, moves: 50,
                    met: (0..<3).map { $0 < stars })
    }

    private static func checkChallenges() {
        let dayA = "2026-03-15"
        let dayB = "2026-03-16"
        let klondikeA = DailyChallenge.make(day: dayA, kind: .klondike)

        expect(klondikeA == DailyChallenge.make(day: dayA, kind: .klondike),
               "일일 도전 고정 시드")
        expect(klondikeA.seed != DailyChallenge.make(day: dayB, kind: .klondike).seed,
               "날짜마다 다른 시드")
        expect(klondikeA.seed != DailyChallenge.make(day: dayA, kind: .spider).seed,
               "게임마다 다른 시드")
        expect(klondikeA.options.klondikeDraw == 1,
               "일일 클론다이크 1장", "\(klondikeA.options.klondikeDraw)")
        expect(DailyChallenge.make(day: dayA, kind: .spider).options.spiderSuits == 1,
               "일일 스파이더 1무늬")
        expect(klondikeA.goals.count == 3 && klondikeA.goals.first == .win,
               "목표 3개·첫 목표 승리")
        var dailyTiersOK = true
        for offset in 0..<30 {
            let day = DailyClock.offset(dayA, by: offset)
            for kind in GameKind.allCases {
                let tier = DailyChallenge.make(day: day, kind: kind).difficultyTier
                dailyTiersOK = dailyTiersOK && (0...3).contains(tier)
            }
        }
        expect(dailyTiersOK, "일일 난이도 0~3")

        expect(DailyClock.offset(dayA, by: 1) == dayB, "날짜 +1", DailyClock.offset(dayA, by: 1))
        expect(DailyClock.offset("2026-03-01", by: -1) == "2026-02-28",
               "날짜 -1", DailyClock.offset("2026-03-01", by: -1))
        let recent = DailyClock.recentDays(endingOn: dayA, count: 7)
        expect(recent.count == 7 && recent.last == dayA, "최근 7일 달력")
        expect(DailyClock.dayOrdinal(dayB) == DailyClock.dayOrdinal(dayA) + 1, "날짜 순번")

        let game = GameFactory.make(kind: .pyramid, seed: 99)
        expect(!DailyGoal.win.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false),
               "승리 목표 미달")
        expect(DailyGoal.score(0).isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false),
               "점수 목표 달성")
        expect(DailyGoal.moves(0).isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false),
               "이동 목표 달성")
        expect(!DailyGoal.time(10).isMet(game: game, elapsed: 11, usedUndo: false, usedHint: false),
               "시간 목표 초과")
        expect(DailyGoal.noUndo.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false)
               && !DailyGoal.noUndo.isMet(game: game, elapsed: 10, usedUndo: true, usedHint: false),
               "실행 취소 목표")
        expect(DailyGoal.noHint.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false)
               && !DailyGoal.noHint.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: true),
               "힌트 목표")

        var state = DailyState()
        for offset in 0..<3 {
            let day = DailyClock.offset(dayA, by: offset)
            state.recordDaily(day: day, kind: .klondike, result: result(stars: 2))
        }
        expect(state.dailyResult(day: dayA, kind: .klondike)?.stars == 2, "별 계산")
        expect(state.currentStreak(kind: .klondike, endingOn: "2026-03-17") == 3, "3일 연속")
        expect(state.displayStreak(kind: .klondike, today: "2026-03-18") == 3,
               "어제까지 연속 유지")
        expect(state.displayStreak(kind: .klondike, today: "2026-03-19") == 0,
               "이틀 지나면 연속 종료")
        expect(state.bestStreak(kind: .klondike) == 3, "최고 연속")
        expect(state.totalStars == 6, "누적 별", "\(state.totalStars)")
        expect(state.recent(kind: .klondike, days: 7, endingOn: "2026-03-17").count == 7,
               "게임별 최근 7일")

        var kinds: Set<GameKind> = []
        var titles: Set<String> = []
        var draws: Set<Int> = []
        var suits: Set<Int> = []
        var goalCountOK = true
        var rulesLocalized = true
        var eventTiersOK = true
        for offset in 0..<10 {
            let day = DailyClock.offset("2026-04-01", by: offset)
            let event = DailyEvent.make(day: day)
            if offset < 7 {
                kinds.insert(event.kind)
                titles.insert(event.titleKey)
            }
            if event.kind == .klondike { draws.insert(event.options.klondikeDraw) }
            if event.kind == .spider { suits.insert(event.options.spiderSuits) }
            goalCountOK = goalCountOK && event.goals.count == 3
            eventTiersOK = eventTiersOK && (0...3).contains(event.difficultyTier)
            rulesLocalized = rulesLocalized
                && L(event.ruleKey) != event.ruleKey
                && L(event.titleKey) != event.titleKey
        }
        expect(kinds.count == 7, "7일간 이벤트 게임 순환", "\(kinds.count)")
        expect(titles.count == 7, "이벤트 제목 순환")
        expect(draws == [1, 3], "이벤트 클론다이크 1/3장 순환", "\(draws)")
        expect(!suits.isEmpty && suits.isSubset(of: [1, 2, 4]),
               "이벤트 스파이더 무늬", "\(suits)")
        expect(goalCountOK, "이벤트 목표 3개")
        expect(eventTiersOK, "이벤트 난이도 0~3")
        expect(rulesLocalized, "이벤트 문구 번역")
    }

    private static func checkStarClub() {
        expect(StarClub.threshold(1) == 0, "레벨 1 별 0")
        expect(StarClub.threshold(2) == 3, "레벨 2 별 3")
        expect(StarClub.threshold(3) == 9, "레벨 3 별 9")
        expect(StarClub.threshold(20) == 570, "레벨 20 별 570", "\(StarClub.threshold(20))")

        expect(StarClub.level(for: 0) == 1, "별 0 → 레벨 1")
        expect(StarClub.level(for: 2) == 1, "별 2 → 레벨 1")
        expect(StarClub.level(for: 3) == 2, "별 3 → 레벨 2")
        expect(StarClub.level(for: 8) == 2, "별 8 → 레벨 2")
        expect(StarClub.level(for: 9) == 3, "별 9 → 레벨 3")
        expect(StarClub.level(for: 570) == 20, "별 570 → 레벨 20")
        expect(StarClub.level(for: 9_999) == 20, "최고 레벨 상한")
        expect(StarClub.starsToNext(0) == 3 && StarClub.starsToNext(3) == 6,
               "다음 레벨까지 별")
        expect(StarClub.starsToNext(570) == 0, "최고 레벨 다음 없음")
        expect(StarClub.levelSpan(2) == 6, "레벨 폭")
        expect(abs(StarClub.progress(6) - 0.5) < 0.001, "레벨 진행률", "\(StarClub.progress(6))")
        expect(StarClub.progress(570) == 1, "최고 레벨 진행률")

        expect(StarClub.rewards.map(\.level) == [1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 15, 20],
               "보상 트랙 순서")
        expect(StarClub.rewards.allSatisfy { L($0.titleKey) != $0.titleKey }, "보상 이름 번역")
        expect(StarClub.rewards.allSatisfy { L($0.detailKey) != $0.detailKey }, "보상 종류 번역")

        expect(StarClub.requiredLevel(forTable: "green") == 1, "기본 탁자 레벨 1")
        expect(StarClub.requiredLevel(forTable: "wine") == 2, "와인 탁자 레벨 2")
        expect(StarClub.requiredLevel(forTable: "ocean") == 4, "바다 탁자 레벨 4")
        expect(StarClub.requiredLevel(forTable: "plum") == 6, "자두 탁자 레벨 6")
        expect(StarClub.requiredLevel(forBack: "lattice") == 1, "기본 뒷면 레벨 1")
        expect(StarClub.requiredLevel(forBack: "chevron") == 3, "갈매기 뒷면 레벨 3")
        expect(StarClub.requiredLevel(forBack: "stars") == 5, "별 뒷면 레벨 5")
        expect(StarClub.requiredLevel(forBack: "waves") == 7, "물결 뒷면 레벨 7")
        expect(tableKeys.allSatisfy { StarClub.isUnlocked(table: $0, stars: 1_020) },
               "모든 탁자 해금 가능")
        expect(backKeys.allSatisfy { StarClub.isUnlocked(back: $0, stars: 1_020) },
               "모든 뒷면 해금 가능")

        expect(StarClub.titleKey(for: 1) == "club.badge.rookie", "레벨 1 칭호")
        expect(StarClub.titleKey(for: 8) == "club.badge.bronze", "레벨 8 칭호")
        expect(StarClub.titleKey(for: 20) == "club.badge.legend", "레벨 20 칭호")
        expect(StarClub.nextReward(after: 0)?.level == 2, "다음 보상 계산")
        expect(StarClub.nextReward(after: 570) == nil, "최고 레벨 다음 보상 없음")

        // 명예 I–X와 명예의 전당
        expect(StarClub.honor(for: 569) == 0, "명예 이전")
        expect(StarClub.honor(for: 570) == 1, "570별 명예 I")
        expect(StarClub.honor(for: 619) == 1, "명예 I 유지")
        expect(StarClub.honor(for: 620) == 2, "620별 명예 II")
        expect(StarClub.honor(for: 1_020) == 10, "1,020별 명예 X")
        expect(StarClub.honor(for: 9_999) == 10, "명예 상한")
        expect(StarClub.honorThreshold(1) == 570 && StarClub.honorThreshold(10) == 1_020,
               "명예 문턱")
        expect(StarClub.starsToNextHonor(570) == 50, "명예 II까지 별")
        expect(StarClub.starsToNextHonor(1_020) == 0, "명예 X 다음 없음")
        expect(abs(StarClub.honorProgress(595) - 0.5) < 0.001, "명예 진행률",
               "\(StarClub.honorProgress(595))")
        expect(StarClub.hallTier(for: 1_019) == 0, "전당 이전")
        expect(StarClub.hallTier(for: 1_020) == 1 && StarClub.hallTier(for: 1_069) == 1,
               "전당 1등급")
        expect(StarClub.hallTier(for: 1_070) == 2, "전당 2등급")
        expect(StarClub.starsToNextHall(1_020) == 50, "전당 다음 등급까지 별")
        expect(StarClub.honorRoman(1) == "I" && StarClub.honorRoman(10) == "X",
               "명예 로마 숫자")
        expect(StarClub.honorRewards.map(\.honor) == [2, 4, 6, 8, 10], "명예 보상 순서")
        expect(StarClub.honorRewards.allSatisfy {
            L($0.titleKey) != $0.titleKey && L($0.detailKey) != $0.detailKey
        }, "명예 보상 번역")
        expect((1...StarClub.maxHonor).allSatisfy {
            L(StarClub.honorTitleKey($0)) != StarClub.honorTitleKey($0)
        }, "명예 칭호 번역")
        expect(L("club.badge.honor") != "club.badge.honor", "명예 배지 번역")

        expect(tableKeys.contains("royal") && tableKeys.contains("ember"), "명예 탁자 등록")
        expect(backKeys.contains("laurel") && backKeys.contains("aurora"), "명예 뒷면 등록")
        expect(tableKeys.allSatisfy { L(tableThemes[$0]?.titleKey ?? "") != ($0 as String) },
               "탁자 이름 번역")
        expect(backKeys.allSatisfy { L(backThemes[$0]?.titleKey ?? "") != ($0 as String) },
               "뒷면 이름 번역")

        expect(StarClub.requiredHonor(forTable: "royal") == 2, "왕실 탁자 명예 II")
        expect(StarClub.requiredHonor(forTable: "ember") == 6, "불씨 탁자 명예 VI")
        expect(StarClub.requiredHonor(forBack: "laurel") == 4, "월계관 명예 IV")
        expect(StarClub.requiredHonor(forBack: "aurora") == 8, "오로라 명예 VIII")
        expect(!StarClub.isUnlocked(table: "royal", stars: 570), "명예 I 왕실 잠금")
        expect(StarClub.isUnlocked(table: "royal", stars: 620), "명예 II 왕실 해금")
        expect(StarClub.isUnlocked(back: "aurora", stars: 920), "명예 VIII 오로라 해금")
        expect(!StarClub.isUnlocked(back: "aurora", stars: 919), "명예 VII 오로라 잠금")
        expect(StarClub.nextHonorReward(after: 570)?.honor == 2, "다음 명예 보상")
        expect(StarClub.nextHonorReward(after: 1_020) == nil, "명예 X 다음 보상 없음")
    }

    private static func checkAchievements() {
        var stats = Stats()
        for _ in 0..<10 { stats.recordWin(.klondike, options: .standard, score: 1_000, time: 90) }
        for _ in 0..<3 { stats.recordWin(.spider, options: .standard, score: 600, time: 200) }
        stats.recordLoss(.pyramid, options: .standard)

        var daily = DailyState()
        daily.recordDaily(day: "2026-05-01", kind: .klondike, result: result(stars: 3))
        daily.recordDaily(day: "2026-05-02", kind: .klondike, result: result(stars: 2))
        for offset in 0..<5 {
            let day = DailyClock.offset("2026-05-01", by: offset)
            daily.recordEvent(day: day, result: result(stars: 2))
        }

        var achievements = AchievementState()
        achievements.cleanWins = 10

        let statuses = AchievementCatalog.statuses(stats: stats, daily: daily,
                                                   achievements: achievements)
        expect(statuses.count == AchievementID.allCases.count, "배지 18종",
               "\(statuses.count)")
        expect(statuses.allSatisfy {
            L($0.titleKey) != $0.titleKey && L($0.detailKey) != $0.detailKey
        }, "배지 문구 번역")

        func status(_ id: AchievementID) -> AchievementStatus? {
            statuses.first { $0.id == id.rawValue }
        }

        expect(status(.wins10)?.unlocked == true, "10승 배지")
        expect(status(.wins50)?.unlocked == false, "50승 배지 잠금")
        expect(status(.winKlondike)?.unlocked == true, "클론다이크 배지")
        expect(status(.winAll)?.progress == 2, "전체 게임 배지 진행",
               "\(status(.winAll)?.progress ?? -1)")
        expect(status(.winSpider)?.progress == 3, "게임별 승리 진행")
        expect(status(.dailyFirst)?.progress == 2, "일일 배지 진행")
        expect(status(.dailyStreak3)?.progress == 2, "연속 배지 진행")
        expect(status(.eventBadge5)?.unlocked == true, "이벤트 배지")
        expect(status(.clean10)?.unlocked == true, "무취소 배지")
        expect(status(.speed2Min)?.unlocked == true, "2분 배지")
        expect(abs((status(.winAll)?.fraction ?? -1) - 2.0 / 7.0) < 0.0001,
               "배지 진행률", "\(status(.winAll)?.fraction ?? -1)")

        let empty = AchievementCatalog.statuses(stats: Stats(), daily: DailyState(),
                                                achievements: AchievementState())
        expect(empty.allSatisfy { !$0.unlocked }, "초기 배지 모두 잠금")
    }

    private static func checkDailyFlow() {
        let controller = GameController()
        // 앞선 검사가 남긴 자유 플레이 보물 별을 지우고 별 0에서 시작한다.
        controller.resetProgress()
        let today = DailyClock.todayKey()
        let day = DailyClock.offset(today, by: -1)
        let eventDay = DailyClock.offset(today, by: -2)

        expect(controller.canPlayDaily(day: today), "오늘 날짜 플레이 가능")
        expect(!controller.canPlayDaily(day: DailyClock.offset(today, by: 1)),
               "미래 날짜 차단")
        expect(controller.canPlayDaily(day: controller.dailyWindowStart),
               "두 달 전 1일 플레이 가능")
        expect(controller.dailyWindowStart ==
                DailyClock.addMonths(DailyClock.startOfMonth(today), by: -2),
               "범위 시작은 두 달 전 1일")
        expect(!controller.canPlayDaily(
                day: DailyClock.offset(controller.dailyWindowStart, by: -1)),
               "두 달 전 1일 이전 날짜 차단")

        controller.startDaily(kind: .klondike, day: day)
        expect(controller.activeChallenge?.mode == .daily, "일일 도전 시작")
        expect(controller.activeChallenge?.ranked == true, "첫 도전은 순위전")
        expect(controller.game.seed == DailyChallenge.make(day: day, kind: .klondike).seed,
               "고정 시드로 시작")
        expect(controller.game.options == DailyChallenge.make(day: day, kind: .klondike).options,
               "도전 옵션 적용")
        expect(controller.dailyLandingDay() == day,
               "도전 중 목록은 도전 날짜로 열림", controller.dailyLandingDay())

        controller.startDaily(kind: .klondike, day: day)
        expect(controller.activeChallenge != nil, "진행 중 도전 유지")

        controller.newGame(kind: .klondike)
        expect(controller.dailyState.dailyResult(day: day, kind: .klondike)?.outcome == .abandoned,
               "새 게임은 기권 처리")
        expect(controller.activeChallenge == nil, "기권 후 도전 해제")
        expect(controller.dailyLandingDay() == today,
               "도전 없으면 목록은 오늘로 열림", controller.dailyLandingDay())
        expect(controller.dailyState.dailyResult(day: day, kind: .klondike)?.stars == 0,
               "기권은 별 없음")

        controller.startDaily(kind: .klondike, day: day)
        expect(controller.activeChallenge?.ranked == false, "재도전은 연습")
        controller.newGame(kind: .klondike)
        expect(controller.dailyState.dailyResult(day: day, kind: .klondike)?.outcome == .abandoned,
               "연습은 기록을 덮지 않음")

        controller.startEvent(day: eventDay)
        expect(controller.activeChallenge?.mode == .event, "이벤트 시작")
        expect(controller.activeChallenge?.ranked == true, "첫 이벤트는 순위전")
        expect(controller.dailyLandingDay() == eventDay,
               "이벤트 중 목록은 이벤트 날짜로 열림", controller.dailyLandingDay())
        expect(controller.game.options == DailyEvent.make(day: eventDay).options,
               "이벤트 옵션 적용")
        controller.newGame(kind: .klondike)
        expect(controller.dailyState.eventResult(day: eventDay)?.outcome == .abandoned,
               "이벤트 기권 기록")

        expect(controller.totalStars == 0, "기권만으로는 별 없음")
        expect(controller.starLevel == 1, "별 0은 레벨 1")
        expect(controller.availableTableKeys == ["green", "blue", "dark"],
               "레벨 1 탁자 3종", "\(controller.availableTableKeys)")
        expect(controller.availableBackKeys == ["lattice", "rays", "dots"],
               "레벨 1 뒷면 3종", "\(controller.availableBackKeys)")
        expect(controller.dailyStarsPossible == 25, "하루 최대 별 25")
    }

    private static func checkDailyWin() {
        let controller = GameController()
        // checkDailyFlow가 쓰지 않은 날짜(같은 창 안)에서 순위전으로 시작한다.
        let day = DailyClock.offset(DailyClock.todayKey(), by: -3)
        let kind = GameKind.klondike

        controller.startDaily(kind: kind, day: day)
        clear(controller.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()

        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.status == .won, "도전 승리 판정")

        let result = controller.dailyState.dailyResult(day: day, kind: kind)
        expect(result?.outcome == .won, "도전 결과 기록")
        expect(result?.met.first == true, "도전 승리 목표 달성")
        expect(result?.stars == (result?.met.filter { $0 }.count ?? -1), "도전 별 계산")
        expect(controller.lastChallengeSummary != nil, "도전 결과 요약 생성")
        expect(controller.activeChallenge == nil, "도전 종료")
        expect(controller.dailyState.treasures[
                DailyState.treasureKey(day: day, kind: kind)] == true,
               "승리 판은 보물 3/3 기록")
        expect(controller.dailyState.twists[day] == true, "일일 변형 달성 기록")
        expect(controller.currentTreasureHunt?.day == day,
               "결과 패널에서도 도전 날짜 보물 유지")
        let winHunt = TreasureHunt.make(day: day, kind: kind,
                                        options: controller.game.options)
        expect(!controller.isTreasure(card(winHunt.keys[0].rank, winHunt.keys[0].suit)),
               "수령한 보물은 금테 해제")
        expect(controller.totalStars >= (result?.stars ?? -1) + 2, "별 클럽 별 반영",
               "\(controller.totalStars) / \(result?.stars ?? -1)")
        expect(controller.achievementStatus(id: "daily.first")?.unlocked == true,
               "일일 배지 획득")
        expect(controller.achievementStatus(id: "daily.win")?.unlocked == true,
               "일일 승리 배지 획득")

        controller.returnToChallengeList()
        expect(controller.showDaily, "일일 결과에서 목록으로 복귀")
        expect(!controller.showWin, "일일 결과 패널 닫힘")
    }

    // MARK: v0.4.3 날짜 선택 달력

    private static func checkDailyCalendar() {
        let controller = GameController()
        let today = DailyClock.todayKey()

        let monthStart = DailyClock.startOfMonth(today)
        let days = DailyClock.days(inMonthOf: today)
        expect(days.first == monthStart, "달 시작일")
        expect((28...31).contains(days.count), "달 날짜 수", "\(days.count)")
        expect(days.allSatisfy { $0.hasPrefix(String(monthStart.prefix(7))) },
               "같은 달 날짜만")
        let index = DailyClock.weekdayIndex(today)
        expect((0..<7).contains(index), "요일 인덱스", "\(index)")

        let previous = DailyClock.addMonths(monthStart, by: -1)
        expect(previous < monthStart, "이전 달 이동")
        expect(DailyClock.addMonths(monthStart, by: 1) > monthStart, "다음 달 이동")
        expect(!DailyClock.monthDisplay(monthStart).isEmpty, "달 이름 표시")

        var state = DailyState()
        let day = DailyClock.offset(today, by: -1)
        expect(state.summary(on: day).status == .none, "기록 없음 상태")
        let met = [true, false, false]
        state.recordDaily(day: day, kind: .klondike,
                          result: DailyResult(outcome: .won, score: 100,
                                              time: 10, moves: 5, met: met))
        expect(state.summary(on: day).wins == 1, "승리 집계")
        expect(state.summary(on: day).status == .partial, "일부 승리 상태")
        expect(state.summary(on: day).passed, "패스 표시")
        for kind in GameKind.allCases.dropFirst() {
            state.recordDaily(day: day, kind: kind,
                              result: DailyResult(outcome: .won, score: 100,
                                                  time: 10, moves: 5, met: met))
        }
        expect(state.summary(on: day).played == GameKind.allCases.count,
               "전체 게임 집계")
        expect(state.summary(on: day).status == .cleared, "전부 클리어 상태")

        let lost = DailyClock.offset(today, by: -2)
        state.recordDaily(day: lost, kind: .spider,
                          result: DailyResult(outcome: .lost, score: 10,
                                              time: 20, moves: 8, met: met))
        expect(state.summary(on: lost).status == .failed, "실패 상태")
        expect(state.summary(on: lost).failed == 1, "실패 집계")
        expect(!state.summary(on: lost).passed, "패배는 패스 아님")

        controller.startDaily(kind: .klondike, day: DailyClock.offset(today, by: 1))
        expect(controller.activeChallenge == nil, "미래 날짜 시작 차단")
        controller.startDaily(kind: .klondike,
                              day: DailyClock.offset(controller.dailyWindowStart, by: -1))
        expect(controller.activeChallenge == nil, "범위 이전 날짜 시작 차단")
    }

    // MARK: v0.5 오늘의 보물·임무·변형

    private static func checkDailyExtras() {
        let day = "2026-05-10"
        let dayB = "2026-05-11"
        let options = GameOptions.standard

        // 1) 보물: 날짜·게임 고정, 3장, 랭크 중복 없음
        let hunt = TreasureHunt.make(day: day, kind: .klondike, options: options)
        expect(hunt == TreasureHunt.make(day: day, kind: .klondike, options: options),
               "보물 날짜 고정")
        expect(hunt.keys.count == TreasureHunt.count, "보물 3장", "\(hunt.keys.count)")
        expect(Set(hunt.keys).count == hunt.keys.count, "보물 카드 중복 없음")
        expect(Set(hunt.keys.map(\.rank)).count == hunt.keys.count, "보물 랭크 중복 없음")
        expect(hunt != TreasureHunt.make(day: dayB, kind: .klondike, options: options),
               "보물 날짜마다 다름")
        expect(hunt != TreasureHunt.make(day: day, kind: .spider, options: options),
               "보물 게임마다 다름")

        let spider1 = TreasureHunt.make(day: day, kind: .spider,
                                        options: GameOptions(spiderSuits: 1))
        expect(spider1.keys.allSatisfy { $0.suit == .spades },
               "스파이더 1무늬 보물은 스페이드")
        let spider2 = TreasureHunt.make(day: day, kind: .spider,
                                        options: GameOptions(spiderSuits: 2))
        expect(spider2.keys.allSatisfy { $0.suit == .spades || $0.suit == .hearts },
               "스파이더 2무늬 보물 무늬 제한")

        // 수집 판정: 판에 있으면 미수집, 파운데이션 도달·판에서 제거는 수집.
        let game = GameFactory.make(kind: .klondike, seed: 7)
        clear(game)
        let keys = hunt.keys
        put(game, .tableau, 0, keys.map { card($0.rank, $0.suit) })
        expect(hunt.collectedCount(in: game) == 0, "판에 있으면 미수집")
        put(game, .tableau, 0, keys.dropFirst().map { card($0.rank, $0.suit) })
        put(game, .foundation, 0, [card(keys[0].rank, keys[0].suit)])
        expect(hunt.collectedCount(in: game) == 1, "파운데이션 도달은 수집")
        expect(hunt.isTreasure(card(keys[0].rank, keys[0].suit)), "보물 카드 판별")
        let other = Suit.allCases.first { suit in
            !keys.contains { $0.suit == suit && $0.rank == .ace }
        } ?? .spades
        expect(!hunt.isTreasure(card(.ace, other)), "보물 아닌 카드 판별")
        put(game, .tableau, 0, [])
        expect(hunt.collectedCount(in: game) == 3, "판에서 사라지면 수집",
               "\(hunt.collectedCount(in: game))")

        // 2) 임무: 3개·중복 없음·핵심 1개, 날짜 고정
        let plan = MissionPlan.make(day: day)
        expect(plan == MissionPlan.make(day: day), "임무 날짜 고정")
        expect(plan.missions.count == MissionPlan.count, "임무 3개")
        expect(Set(plan.missions.map(\.kind)).count == plan.missions.count, "임무 중복 없음")
        expect(plan.missions.filter { $0.kind.isCore }.count == 1, "핵심 임무 1개")
        var missionKinds = Set<MissionKind>()
        for offset in 0..<24 {
            let daily = MissionPlan.make(day: DailyClock.offset(day, by: offset))
            missionKinds.formUnion(daily.missions.map(\.kind))
        }
        expect(missionKinds.count > MissionPlan.count, "날짜마다 임무가 달라짐",
               "\(missionKinds.count)종")

        var counters = MissionDay()
        counters.wins = 1
        counters.cleanWins = 1
        counters.finished = 2
        counters.score = 1_500
        counters.dailyWins = 1
        var progressState = DailyState()
        progressState.recordTreasure(day: day, kind: .klondike)
        progressState.recordTwist(day: day)
        expect(plan.progress(.wins2, missions: counters, daily: progressState,
                             today: day) == 1, "임무 승리 진행")
        expect(plan.progress(.clean1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 무취소 진행")
        expect(plan.progress(.plays3, missions: counters, daily: progressState,
                             today: day) == 2, "임무 플레이 진행")
        expect(plan.progress(.score2000, missions: counters, daily: progressState,
                             today: day) == 1_500, "임무 점수 진행")
        expect(plan.progress(.daily1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 일일 승리 진행")
        expect(plan.progress(.treasure1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 보물 진행")
        expect(plan.progress(.twist1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 변형 진행")
        expect(plan.progress(.event1, missions: counters, daily: progressState,
                             today: day) == 0, "임무 이벤트 미진행")

        // 3) 변형: 날짜 고정, 4종, 달성 조건
        expect(DailyTwist.make(day: day) == DailyTwist.make(day: day), "변형 날짜 고정")
        expect(DailyTwist.noUndo.isMet(won: true, elapsed: 10,
                                       usedUndo: false, usedHint: false),
               "취소 금지 달성")
        expect(!DailyTwist.noUndo.isMet(won: true, elapsed: 10,
                                        usedUndo: true, usedHint: false),
               "취소 사용 시 미달")
        expect(!DailyTwist.noUndo.isMet(won: false, elapsed: 10,
                                        usedUndo: false, usedHint: false),
               "변형은 승리 필요")
        expect(DailyTwist.noHint.isMet(won: true, elapsed: 10,
                                       usedUndo: false, usedHint: false)
               && !DailyTwist.noHint.isMet(won: true, elapsed: 10,
                                           usedUndo: false, usedHint: true),
               "힌트 금지 달성")
        expect(DailyTwist.timeLimit.isMet(won: true,
                                          elapsed: DailyTwist.timeLimitSeconds,
                                          usedUndo: false, usedHint: false)
               && !DailyTwist.timeLimit.isMet(won: true,
                                              elapsed: DailyTwist.timeLimitSeconds + 1,
                                              usedUndo: false, usedHint: false),
               "시간 제한 달성")
        expect(DailyTwist.cleanSheet.isMet(won: true, elapsed: 10,
                                           usedUndo: false, usedHint: false)
               && !DailyTwist.cleanSheet.isMet(won: true, elapsed: 10,
                                               usedUndo: true, usedHint: false)
               && !DailyTwist.cleanSheet.isMet(won: true, elapsed: 10,
                                               usedUndo: false, usedHint: true),
               "무결점 달성")
        var twistKinds = Set<DailyTwist>()
        for offset in 0..<40 {
            twistKinds.insert(DailyTwist.make(day: DailyClock.offset(day, by: offset)))
        }
        expect(twistKinds.count == DailyTwist.allCases.count, "변형 4종 순환",
               "\(twistKinds.count)종")
        expect(L(DailyTwist.noUndo.titleKey) != DailyTwist.noUndo.titleKey
               && L(DailyTwist.cleanSheet.detailKey) != DailyTwist.cleanSheet.detailKey,
               "변형 문구 번역")

        // 4) 별 합산
        var state = DailyState()
        expect(state.dailyStars(on: day) == 0, "보너스 없음")
        state.recordTreasure(day: day, kind: .klondike)
        state.recordTreasure(day: day, kind: .spider)
        state.recordTwist(day: day)
        state.missionRewardDays.insert(day)
        expect(state.treasureCount(on: day) == 2, "보물 집계", "\(state.treasureCount(on: day))")
        expect(state.treasureCount(on: dayB) == 0, "다른 날짜 보물 없음")
        expect(state.dailyStars(on: day) == 4, "보물·변형·임무 별 합산",
               "\(state.dailyStars(on: day))")
        expect(state.totalStars == 4, "누적 별에 보너스 합산", "\(state.totalStars)")
        expect(state.summary(on: day).stars == 4, "요약 별에 보너스 합산")

        // 5) 저장 호환
        var round = DailyState()
        round.recordTreasure(day: day, kind: .klondike)
        round.recordTwist(day: day)
        var missionDay = MissionDay()
        missionDay.wins = 2
        missionDay.score = 1_500
        round.setMissionDay(missionDay, for: day)
        round.missionRewardDays.insert(day)
        if let data = try? JSONEncoder().encode(round),
           let back = try? JSONDecoder().decode(DailyState.self, from: data) {
            expect(back.treasures == round.treasures && back.twists == round.twists
                   && back.missionRewardDays == round.missionRewardDays
                   && back.missionDay(day) == missionDay,
                   "보물·임무·변형 저장 왕복")
            expect(back.dailyStars(on: day) == 3, "저장 후 별 유지")
        } else {
            expect(false, "보물·임무·변형 인코딩")
        }

        let legacy = #"{"daily":{"2026-05-10|klondike":{"outcome":"won","score":10,"time":5,"moves":3,"met":[true,false,false]}}}"#
        if let old = try? JSONDecoder().decode(DailyState.self, from: Data(legacy.utf8)) {
            expect(old.treasures.isEmpty && old.twists.isEmpty
                   && old.missions.isEmpty && old.missionRewardDays.isEmpty,
                   "기존 daily.json 새 필드 기본값")
            expect(old.dailyStars(on: day) == 1, "기존 기록 별 유지")
        } else {
            expect(false, "기존 daily.json 디코드")
        }

        // 6) 컨트롤러 연결: 자유 플레이 보물 표시·수집 기록
        let controller = GameController()
        controller.newGame(kind: .klondike)
        guard let live = controller.currentTreasureHunt else {
            expect(false, "자유 플레이 보물 표시")
            return
        }
        expect(live.day == controller.today && live.kind == .klondike,
               "자유 플레이 보물 날짜·게임")
        expect(controller.currentTreasureHunt == live, "보물 캐시 재사용")

        clear(controller.game)
        let liveKeys = live.keys
        for (index, key) in liveKeys.enumerated() {
            put(controller.game, .foundation, index, [card(key.rank, key.suit)])
        }
        let freeSuits = Set(liveKeys.map(\.suit))
        let aceSuit = Suit.allCases.first { !freeSuits.contains($0) } ?? .spades
        put(controller.game, .tableau, 0, [card(.ace, aceSuit)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        let treasureKey = DailyState.treasureKey(day: controller.today, kind: .klondike)
        expect(controller.dailyState.treasures[treasureKey] == true,
               "자유 플레이 보물 3/3 기록")
        expect(controller.dailyState.totalStars >= 1, "보물 별이 별 클럽에 합산")
        expect(controller.treasureClaimed, "보물 칩 수령 표시")

        // 7) 변형이 붙은 일일 도전의 힌트·취소 차단
        let twistDay = DailyClock.offset(DailyClock.todayKey(), by: -6)
        let blocker = GameController()
        blocker.startDaily(kind: .klondike, day: twistDay)
        let twist = DailyTwist.make(day: twistDay)
        expect(blocker.activeDailyTwist == twist, "일일 도전에 그날의 변형 적용")
        if twist.blocksHint {
            expect(!blocker.canHint, "힌트 금지 변형은 힌트 차단")
            blocker.showHint()
            expect(blocker.message == L("msg.twist.noHint"), "힌트 금지 안내")
        } else {
            expect(blocker.canHint, "힌트 가능한 변형")
        }
        if twist.blocksUndo {
            blocker.undo()
            expect(blocker.message == L("msg.twist.noUndo"), "취소 금지 안내")
        }
        expect(blocker.activeChallengeInfo?.twist == twist, "도전 배너에 변형 표시")
        blocker.newGame(kind: .klondike)
    }

    // MARK: v0.4 자동 이동·자동 클리어

    private static func checkAutoPlay() {
        let legacy = #"{"table":"green","back":"lattice"}"#
        let decoded = try? JSONDecoder().decode(AppSettings.self,
                                                from: Data(legacy.utf8))
        expect(decoded?.autoMoveEnabled == true, "기존 설정 자동 이동 기본 켜짐")
        expect(decoded?.autoFinishEnabled == true, "기존 설정 자동 클리어 기본 켜짐")

        var custom = AppSettings()
        custom.autoMoveEnabled = false
        custom.autoFinishEnabled = false
        if let data = try? JSONEncoder().encode(custom),
           let back = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(!back.autoMoveEnabled && !back.autoFinishEnabled,
                   "자동 기능 설정 저장·복원")
        } else {
            expect(false, "자동 기능 설정 인코딩")
        }

        // 2는 안전한 카드라 파운데이션으로 자동 이동한다.
        let mover = GameController()
        mover.newGame(kind: .freeCell)
        clear(mover.game)
        put(mover.game, .foundation, 0, [card(.ace, .spades)])
        put(mover.game, .tableau, 0, [card(.king, .spades)])
        put(mover.game, .tableau, 1, [card(.queen, .hearts)])
        put(mover.game, .tableau, 2, [card(.two, .spades)])
        mover.bump()
        mover.autoMoveSafeCards()
        expect(mover.game.topCard(PileID(.foundation, 0))?.rank == .two,
               "2는 자동으로 파운데이션")
        expect(mover.game.pile(PileID(.tableau, 2)).isEmpty,
               "자동 이동 후 원래 열 비움")

        // 5는 반대색 파운데이션이 4에 못 미치면 올리지 않는다.
        let cautious = GameController()
        cautious.newGame(kind: .klondike)
        clear(cautious.game)
        put(cautious.game, .foundation, 0,
            Rank.allCases.prefix(4).map { card($0, .hearts) })
        put(cautious.game, .waste, 0, [card(.five, .hearts)])
        cautious.bump()
        cautious.autoMoveSafeCards()
        expect(cautious.game.topCard(PileID(.waste, 0))?.rank == .five,
               "안전하지 않은 5는 그대로")
        put(cautious.game, .foundation, 1,
            Rank.allCases.prefix(4).map { card($0, .clubs) })
        cautious.autoMoveSafeCards()
        expect(cautious.game.topCard(PileID(.waste, 0))?.rank == .five,
               "반대색 한쪽만 4면 아직 대기")
        put(cautious.game, .foundation, 2,
            Rank.allCases.prefix(4).map { card($0, .spades) })
        cautious.autoMoveSafeCards()
        expect(cautious.game.topCard(PileID(.foundation, 0))?.rank == .five,
               "반대색이 4가 되면 5 자동 이동")

        // 파운데이션 이동만으로 이기는 판은 자동 클리어.
        let closer = GameController()
        closer.newGame(kind: .freeCell)
        clear(closer.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(closer.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(closer.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(closer.game, .tableau, 0, [card(.king, .spades)])
        closer.bump()
        expect(closer.game.status == .playing, "자동 클리어 전 진행 중")
        closer.autoFinishIfPossible()
        expect(closer.game.status == .won, "이길 수 있는 판 자동 클리어")
        expect(closer.game.topCard(PileID(.foundation, 3))?.rank == .king,
               "자동 클리어가 마지막 카드까지 올림")

        // 유콘도 안전한 카드를 파운데이션으로 자동 이동한다.
        let yukonMover = GameController()
        yukonMover.newGame(kind: .yukon)
        clear(yukonMover.game)
        for (index, suit) in [Suit.hearts, .spades, .clubs].enumerated() {
            put(yukonMover.game, .foundation, index,
                Rank.allCases.prefix(4).map { card($0, suit) })
        }
        put(yukonMover.game, .tableau, 0, [card(.five, .hearts)])
        yukonMover.bump()
        yukonMover.autoMoveSafeCards()
        expect(yukonMover.game.topCard(PileID(.foundation, 0))?.rank == .five,
               "유콘 안전 카드 자동 이동")

        // 유콘은 열 재배치가 필요한 종반도 자동 완성한다.
        let yukonCloser = GameController()
        yukonCloser.newGame(kind: .yukon)
        clear(yukonCloser.game)
        for (index, suit) in Suit.allCases.enumerated() {
            put(yukonCloser.game, .foundation, index,
                Rank.allCases.prefix(9).map { card($0, suit) })
        }
        for column in 0..<4 {
            let suit = Suit.allCases[column]
            let kingSuit = Suit.allCases[(column + 2) % 4]
            put(yukonCloser.game, .tableau, column,
                [card(.queen, suit), card(.jack, suit),
                 card(.ten, suit), card(.king, kingSuit)])
        }
        yukonCloser.bump()
        yukonCloser.autoFinishIfPossible()
        expect(yukonCloser.game.status == .won, "유콘 종반 자동 완성")

        // 골프는 스톡이 비고 둘 곳이 하나뿐일 때 자동으로 걷어낸다.
        let golfer = GameController()
        golfer.newGame(kind: .golf)
        clear(golfer.game)
        put(golfer.game, .waste, 0, [card(.five, .hearts)])
        put(golfer.game, .tableau, 0, [card(.six, .spades)])
        put(golfer.game, .tableau, 1, [card(.nine, .clubs)])
        put(golfer.game, .tableau, 2, [card(.king, .diamonds)])
        golfer.bump()
        golfer.autoMoveSafeCards()
        expect(golfer.game.topCard(PileID(.waste, 0))?.rank == .six,
               "골프 외길 자동 이동")
        expect(golfer.game.pile(PileID(.tableau, 0)).isEmpty,
               "골프 자동 이동 후 원래 열 비움")

        // 선택지가 둘 이상이면 사용자 몫으로 남긴다.
        let golferChoice = GameController()
        golferChoice.newGame(kind: .golf)
        clear(golferChoice.game)
        put(golferChoice.game, .waste, 0, [card(.five, .hearts)])
        put(golferChoice.game, .tableau, 0, [card(.six, .spades)])
        put(golferChoice.game, .tableau, 1, [card(.four, .clubs)])
        golferChoice.bump()
        golferChoice.autoMoveSafeCards()
        expect(golferChoice.game.pile(PileID(.tableau, 0)).count == 1
               && golferChoice.game.pile(PileID(.tableau, 1)).count == 1,
               "골프 선택지 둘이면 자동 이동 안 함")

        // 골프 종반은 웨이스트 연결 순서를 찾아 자동 완성한다.
        let golfCloser = GameController()
        golfCloser.newGame(kind: .golf)
        clear(golfCloser.game)
        put(golfCloser.game, .waste, 0, [card(.five, .hearts)])
        put(golfCloser.game, .tableau, 0,
            [card(.seven, .spades), card(.six, .spades)])
        put(golfCloser.game, .tableau, 1, [card(.eight, .clubs)])
        golfCloser.bump()
        golfCloser.autoFinishIfPossible()
        expect(golfCloser.game.status == .won, "골프 종반 자동 완성")
    }

    private static func checkClock() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        expect(!controller.hasStartedClock, "배분 직후에는 시간이 흐르지 않음")
        expect(controller.elapsed == 0, "배분 직후 시간 0", "\(controller.elapsed)")

        // 1초 넘게 화면만 보고 있어도 시간은 그대로여야 한다.
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        expect(controller.elapsed == 0, "첫 이동 전 1초가 지나도 시간 0",
               "\(controller.elapsed)")

        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        put(controller.game, .tableau, 1, [card(.queen, .hearts)])
        // 스톡이 비면 이 배치는 데드엔드라 패배로 판정된다. 시간 검사만 보려고 한 장 둔다.
        put(controller.game, .stock, 0, [card(.two, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.moves == 1, "첫 이동 기록", "\(controller.moves)")
        expect(controller.hasStartedClock, "첫 이동 뒤 시간이 흐름")

        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        expect(controller.elapsed >= 1, "첫 이동 뒤 1초가 지나면 시간이 늘어남",
               "\(controller.elapsed)")

        // 실행 취소는 시간을 멈추지 않는다.
        controller.undo()
        expect(controller.hasStartedClock, "실행 취소해도 시간은 계속 흐름")

        // 새 판·다시 시작은 다시 첫 이동을 기다린다.
        controller.requestRestart()
        if controller.showRestartConfirm { controller.confirmRestart() }
        expect(!controller.hasStartedClock, "다시 시작하면 첫 이동을 기다림")
        expect(controller.elapsed == 0, "다시 시작하면 시간 0", "\(controller.elapsed)")

        controller.newGame(kind: .freeCell)
        expect(!controller.hasStartedClock, "새 게임도 첫 이동을 기다림")

        // 저장 복원: 이동이 있었던 판만 시간이 이어진다.
        controller.newGame(kind: .freeCell)
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.ten, .clubs), card(.nine, .spades)])
        put(controller.game, .tableau, 1, [card(.ten, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 1)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.saveNow()
        let restoredMoved = GameController()
        expect(restoredMoved.hasStartedClock, "이동한 판은 복원해도 시간이 이어짐")

        controller.newGame(kind: .freeCell)
        controller.saveNow()
        let restoredFresh = GameController()
        expect(!restoredFresh.hasStartedClock, "이동 없는 판은 복원해도 시간이 멈춰 있음")
    }

    private static func checkRestart() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        let seed = controller.game.seed
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        put(controller.game, .tableau, 1, [card(.queen, .hearts)])
        // 스톡이 비면 이 배치는 데드엔드라 패배로 판정된다. 진행 검사만 보려고 한 장 둔다.
        put(controller.game, .stock, 0, [card(.two, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.moves == 1, "다시 시작 전 이동 1회", "\(controller.moves)")
        expect(controller.hasProgress, "다시 시작 전 진행 있음")

        controller.requestRestart()
        expect(controller.showRestartConfirm, "진행 중이면 다시 시작 확인")
        controller.confirmRestart()
        expect(!controller.showRestartConfirm, "다시 시작 확인 닫힘")
        expect(controller.game.seed == seed, "같은 판 시드로 다시 시작")
        expect(controller.moves == 0 && controller.score == 0, "이동·점수 초기화")
        expect(controller.elapsed == 0, "시간 초기화")
        expect(controller.kind == .klondike, "게임 종류 유지")

        controller.newGame(kind: .klondike)
        let fresh = controller.game.seed
        controller.requestRestart()
        expect(!controller.showRestartConfirm, "진행 없으면 바로 다시 시작")
        expect(controller.game.seed == fresh, "진행 없어도 같은 시드")

        // 컬렉션 도전은 같은 도전을 다시 연다.
        controller.startCollectionChallenge(id: "game.freeCell#0")
        let challengeSeed = controller.game.seed
        controller.startCollectionChallenge(id: "game.freeCell#0")
        expect(controller.activeChallenge?.id == "game.freeCell#0", "컬렉션 도전 유지")
        controller.restartDeal()
        expect(controller.activeChallenge?.id == "game.freeCell#0",
               "다시 시작해도 같은 컬렉션 도전")
        expect(controller.game.seed == challengeSeed, "컬렉션 도전 시드 유지")
        controller.newGame(kind: .klondike)
    }

    // MARK: v0.7.2 재도전

    private static func checkRetry() {
        let today = "2026-05-20"
        let yesterday = "2026-05-19"
        let expiredDay = "2026-03-31"

        func result(_ outcome: DailyOutcome,
                    _ met: [Bool] = [false, false, false]) -> DailyResult {
            DailyResult(outcome: outcome, score: 100, time: 60, moves: 20, met: met)
        }

        var daily = DailyState()
        daily.recordDaily(day: today, kind: .klondike, result: result(.lost))
        daily.recordDaily(day: today, kind: .spider,
                          result: result(.won, [true, false, false]))
        daily.recordDaily(day: today, kind: .freeCell,
                          result: result(.won, [true, true, true]))
        daily.recordDaily(day: yesterday, kind: .pyramid, result: result(.lost))
        daily.recordDaily(day: expiredDay, kind: .triPeaks, result: result(.lost))
        daily.recordEvent(day: today, result: result(.lost))

        var collections = CollectionState()
        collections.record(challengeID: "game.klondike#0", result: result(.lost))
        collections.record(challengeID: "game.klondike#1",
                           result: result(.won, [true, true, false]))
        collections.record(challengeID: "game.klondike#2",
                           result: result(.won, [true, true, true]))

        var puzzles = PuzzleState()
        puzzles.record(puzzleID: "puzzle.klondike#0", result: result(.lost))
        puzzles.record(puzzleID: "puzzle.klondike#1",
                       result: result(.won, [true, false, true]))

        var weekly = WeeklyState()
        let weekStart = WeekClock.start(day: today)
        _ = weekly.record(weekStart: weekStart, stage: 0, result: result(.lost))
        _ = weekly.record(weekStart: weekStart, stage: 0, result: result(.lost))
        expect(weekly.run(weekStart: weekStart)?.failed == true, "주간 실패 상태")

        let items = RetryCatalog.items(daily: daily, collections: collections,
                                       puzzles: puzzles,
                                       weeklyRun: weekly.run(weekStart: weekStart),
                                       weekStart: weekStart, today: today)

        expect(items.count == 8, "재도전 항목 8개", "\(items.count)")

        // 화면 숫자는 모두 같은 목록에서 나온다. 분류가 겹치지 않으므로
        // 버킷 합·모드 칩 합·상태 칩 합이 총계와 같아야 한다.
        let retrySummary = RetrySummary(items: items)
        expect(retrySummary.total == 8, "요약 총계 8", "\(retrySummary.total)")
        expect(retrySummary.count(.failed) == 3, "미해결 실패 3개",
               "\(retrySummary.count(.failed))")
        expect(retrySummary.count(.partial) == 2, "미해결 부분 2개",
               "\(retrySummary.count(.partial))")
        expect(retrySummary.count(.practice) == 3, "오늘 연습 3개",
               "\(retrySummary.count(.practice))")
        expect(retrySummary.count(.expired) == 0, "만료 항목 없음",
               "\(retrySummary.count(.expired))")
        expect(RetryBucket.allCases.reduce(0) { $0 + retrySummary.count($1) }
               == retrySummary.total, "버킷 합 = 총계")
        expect(RetryStatusFilter.allCases
               .filter { $0 != .all }
               .reduce(0) { $0 + retrySummary.count(for: $1) } == retrySummary.total,
               "상태 칩 합 = 총계")
        expect(RetryModeFilter.allCases
               .filter { $0 != .all }
               .reduce(0) { $0 + retrySummary.count(for: $1) } == retrySummary.total,
               "모드 칩 합 = 총계")
        for filter in RetryModeFilter.allCases {
            expect(retrySummary.count(for: filter)
                   == items.filter(filter.matches).count,
                   "모드 칩 \(filter.rawValue) = 목록 행 수")
        }
        for filter in RetryStatusFilter.allCases {
            expect(retrySummary.count(for: filter)
                   == items.filter(filter.matches).count,
                   "상태 칩 \(filter.rawValue) = 목록 행 수")
        }

        let todayDaily = items.first {
            $0.mode == .daily && $0.day == today && $0.kind == .klondike
        }
        expect(todayDaily?.group == .todayPractice, "오늘 실패는 오늘 연습")
        expect(todayDaily?.action == .practice, "일일은 연습 재도전")
        expect(todayDaily?.isPracticeOnly == true, "일일 연습은 미해결 아님")
        expect(todayDaily?.expired == false, "오늘은 만료 아님")

        expect(!items.contains { $0.mode == .daily && $0.day == yesterday },
               "지난 날짜 연습은 목록에 없음")
        expect(!items.contains { $0.day == expiredDay },
               "기간 지난 날짜는 목록에 없음")

        expect(!items.contains {
            $0.mode == .daily && $0.day == today && $0.kind == .freeCell
        }, "전부 달성한 일일은 제외")
        expect(!items.contains {
            $0.mode == .daily && $0.day == today && $0.kind == .triPeaks
        }, "시작 안 한 도전은 제외")

        let collection = items.first {
            $0.mode == .collection && $0.challengeID == "game.klondike#0"
        }
        expect(collection?.action == .retry, "컬렉션은 기록 갱신 재도전")
        expect(collection?.group == .ready, "컬렉션은 바로 재도전")

        let puzzle = items.first { $0.mode == .puzzle }
        expect(puzzle?.action == .retry, "퍼즐은 기록 갱신 재도전")

        let weeklyItem = items.first { $0.mode == .weekly }
        expect(weeklyItem?.action == .weeklyRestart, "주간은 원정대 재시작")
        expect(weeklyItem?.status == .failed, "주간은 실패")

        expect(items.first?.group == .ready, "실행 가능한 항목이 먼저")

        // 별을 모두 채우면 목록에서 사라진다.
        var improved = collections
        improved.record(challengeID: "game.klondike#1",
                        result: result(.won, [true, true, true]))
        let resolved = RetryCatalog.items(daily: daily, collections: improved,
                                          puzzles: puzzles,
                                          weeklyRun: weekly.run(weekStart: weekStart),
                                          weekStart: weekStart, today: today)
        expect(!resolved.contains { $0.challengeID == "game.klondike#1" },
               "별을 모두 채운 컬렉션은 사라짐")

        // 원정대를 다시 시작하면 실패 항목도 사라진다.
        var restarted = weekly
        restarted.restart(weekStart: weekStart)
        let afterRestart = RetryCatalog.items(
            daily: daily, collections: collections, puzzles: puzzles,
            weeklyRun: restarted.run(weekStart: weekStart),
            weekStart: weekStart, today: today)
        expect(!afterRestart.contains { $0.mode == .weekly },
               "원정대를 다시 시작하면 사라짐")

        var summaryState = DailyState()
        summaryState.recordEvent(day: today, result: result(.won, [true, true, true]))
        expect(summaryState.summary(on: today).status == .partial,
               "이벤트만 이기면 부분")
        summaryState.recordDaily(day: today, kind: .klondike,
                                 result: result(.abandoned))
        let summary = summaryState.summary(on: today)
        expect(summary.status == .partial, "기권+이벤트 승리는 부분")
        expect(summary.failed == 1 && summary.abandoned == 1, "기권 집계")

        var allLost = DailyState()
        for kind in GameKind.allCases {
            allLost.recordDaily(day: today, kind: kind, result: result(.lost))
        }
        expect(allLost.summary(on: today).status == .failed, "전부 실패 상태")
        expect(allLost.summary(on: today).failed == GameKind.allCases.count,
               "전부 실패 집계")

        // 컨트롤러: 재도전은 연습으로 시작하고 기존 기록을 바꾸지 않는다.
        let realToday = DailyClock.todayKey()
        let practiceController = GameController()
        var liveDaily = DailyState()
        liveDaily.recordDaily(day: realToday, kind: .klondike,
                              result: result(.lost))
        practiceController.restoreProgress(stats: Stats(), daily: liveDaily,
                                           achievements: AchievementState())
        let practiceItem = practiceController.retryItems.first {
            $0.mode == .daily && $0.day == realToday && $0.kind == .klondike
        }
        expect(practiceItem != nil, "컨트롤러 재도전 항목")
        expect(practiceController.retryFailedCount == 0,
               "연습 항목은 미해결 배지에 안 셈")
        expect(practiceController.retryPracticeCount == 1, "연습 항목 수")
        if let practiceItem {
            practiceController.performRetry(practiceItem)
            expect(practiceController.activeChallenge?.mode == .daily,
                   "재도전은 일일 시작")
            expect(practiceController.activeChallenge?.ranked == false,
                   "재도전은 연습")
            expect(practiceController.dailyState
                    .dailyResult(day: realToday, kind: .klondike)?.outcome == .lost,
                   "연습은 기록을 바꾸지 않음")
        }

        // 순위전 진행 중 다른 도전을 시작하면 기권으로 남는다.
        let guardController = GameController()
        guardController.restoreProgress(stats: Stats(), daily: DailyState(),
                                        collections: collections,
                                        achievements: AchievementState())
        // 앞선 검사에서 저장된 진행 중 도전을 버리고 깨끗한 상태로 시작한다.
        guardController.newGame(kind: .klondike)
        guardController.startDaily(kind: .klondike, day: realToday)
        expect(guardController.activeChallenge?.ranked == true, "새 일일은 순위전")
        if let collectionItem = guardController.retryItems.first(where: {
            $0.mode == .collection
        }) {
            guardController.performRetry(collectionItem)
            expect(guardController.activeChallenge?.mode == .collection,
                   "컬렉션 재도전 시작")
            expect(guardController.dailyState
                    .dailyResult(day: realToday, kind: .klondike)?.outcome == .abandoned,
                   "순위전은 기권 기록")
        }

        // 뒤 검사가 깨끗한 저장 상태에서 시작하도록 되돌린다.
        guardController.newGame(kind: .klondike)
        guardController.restoreProgress(stats: Stats(), daily: DailyState(),
                                        achievements: AchievementState())
    }

    // MARK: v0.4 컬렉션

    private static func scoreGoal(_ challenge: CollectionChallengeDef) -> Int {
        if case .score(let value) = challenge.goals[1] { return value }
        return 0
    }

    private static func checkCollections() {
        let all = CollectionCatalog.all
        expect(all.count == 13, "컬렉션 13개", "\(all.count)")
        expect(CollectionCatalog.gameCollections.count == 5, "게임 컬렉션 5개")
        expect(CollectionCatalog.mixedCollections.count == 8, "혼합 컬렉션 8개")
        expect(CollectionCatalog.gameCollections.allSatisfy { $0.challenges.count == 8 },
               "게임 컬렉션 도전 8개")
        expect(CollectionCatalog.mixedCollections.allSatisfy { $0.challenges.count == 5 },
               "혼합 컬렉션 도전 5개")
        expect(Set(all.map(\.id)).count == all.count, "컬렉션 id 고유")

        let challengeIDs = all.flatMap { $0.challenges.map(\.id) }
        expect(challengeIDs.count == 80, "도전 80개", "\(challengeIDs.count)")
        expect(Set(challengeIDs).count == challengeIDs.count, "도전 id 고유")
        expect(challengeIDs.allSatisfy { CollectionCatalog.hasVerifiedSeed($0) },
               "80도전 모두 감사 확인 시드")
        expect(all.allSatisfy { (0...3).contains($0.difficultyTier) },
               "컬렉션 대표 난이도 0~3")

        // 컬렉션 도전은 경계 안에서 승리를 확인한 판만 쓴다. 4무늬 스파이더는 제외한다.
        let collectionChallenges = all.flatMap(\.challenges)
        expect(collectionChallenges.allSatisfy { $0.options.spiderSuits != 4 },
               "컬렉션 스파이더 4무늬 제외")
        let maxScore: [GameKind: Int] = [.klondike: 700, .freeCell: 500, .spider: 1_100,
                                         .pyramid: 520, .triPeaks: 650]
        let minMoves: [GameKind: Int] = [.klondike: 60, .freeCell: 52, .spider: 60,
                                          .pyramid: 14, .triPeaks: 52]
        var goalsAchievable = true
        for challenge in collectionChallenges {
            for goal in challenge.goals {
                switch goal {
                case .score(let value):
                    goalsAchievable = goalsAchievable && value <= (maxScore[challenge.kind] ?? value)
                case .moves(let value):
                    goalsAchievable = goalsAchievable && value >= (minMoves[challenge.kind] ?? value)
                default:
                    break
                }
            }
        }
        expect(goalsAchievable, "도전 목표가 게임 상한·최소 이동 안에 있음")

        guard let klondike = CollectionCatalog.collection(id: "game.klondike") else {
            expect(false, "클론다이크 컬렉션 조회")
            return
        }
        expect(klondike.challenges.allSatisfy { $0.goals.count == 3 && $0.goals.first == .win },
               "도전 목표 3개·첫 목표 승리")
        expect(klondike.challenges[0].options.klondikeDraw == 1
               && klondike.challenges[1].options.klondikeDraw == 3,
               "도전마다 1/3장 교대")
        expect(klondike.starTarget == 24 && klondike.crownTarget == 8,
               "게임 컬렉션 목표 24별·8왕관",
               "\(klondike.starTarget)/\(klondike.crownTarget)")
        expect(scoreGoal(klondike.challenges[6]) > scoreGoal(klondike.challenges[0]),
               "도전이 갈수록 어려워짐",
               "\(scoreGoal(klondike.challenges[6])) vs \(scoreGoal(klondike.challenges[0]))")

        if let spider = CollectionCatalog.collection(id: "game.spider") {
            let suits = Set(spider.challenges.map(\.options.spiderSuits))
            expect(suits == [1, 2], "스파이더 컬렉션 1·2무늬", "\(suits.sorted())")
            expect(spider.challenges.allSatisfy { $0.kind == .spider }, "스파이더 도전은 스파이더")
        } else {
            expect(false, "스파이더 컬렉션 조회")
        }

        if let classic = CollectionCatalog.collection(id: "mixed.classic") {
            let kinds = Set(classic.challenges.map(\.kind))
            expect(kinds.count == 5, "혼합 컬렉션은 5게임", "\(kinds.count)")
        } else {
            expect(false, "클래식 컬렉션 조회")
        }

        if let first = CollectionCatalog.challenge(id: "game.klondike#3") {
            expect(first.challenge == klondike.challenges[3], "도전 정의 고정")
            expect(first.collection.id == "game.klondike", "도전으로 컬렉션 조회")
        } else {
            expect(false, "도전 id 조회")
        }
        expect(CollectionCatalog.challenge(id: "nope#0") == nil, "없는 도전은 nil")
        expect(CollectionCatalog.collection(id: "nope") == nil, "없는 컬렉션은 nil")

        expect(all.allSatisfy { L($0.titleKey) != $0.titleKey }, "컬렉션 이름 번역")
        expect(all.allSatisfy { L($0.subtitleKey) != $0.subtitleKey }, "컬렉션 설명 번역")
        expect(all.allSatisfy { collection in
            collection.challenges.allSatisfy {
                L($0.difficultyKey) != $0.difficultyKey
                    && L($0.ruleKey) != $0.ruleKey
                    && $0.goals.allSatisfy { !$0.label.isEmpty && !$0.shortLabel.isEmpty }
            }
        }, "도전 문구 번역")

        expect(CollectionCatalog.collection(id: "mixed.easy")?.unlockLevel == 1,
               "이지는 레벨 1")
        expect(CollectionCatalog.collection(id: "mixed.xbox20")?.unlockLevel == 8,
               "Xbox 20주년은 레벨 8")

        var state = CollectionState()
        state.record(challengeID: "game.klondike#0", result: result(stars: 3))
        state.record(challengeID: "game.klondike#1", result: result(stars: 1))
        let progress = state.progress(for: klondike)
        expect(progress.stars == 4 && progress.crowns == 2 && progress.cleared == 2,
               "컬렉션 진행도 계산",
               "\(progress.stars)별 \(progress.crowns)왕관 \(progress.cleared)완료")
        expect(abs(progress.xp - 0.25) < 0.001, "컬렉션 XP", "\(progress.xp)")
        expect(state.totalStars == 4 && state.totalCrowns == 2, "컬렉션 누적 별·왕관")

        state.record(challengeID: "game.klondike#0", result: result(stars: 1))
        expect(state.result(challengeID: "game.klondike#0")?.stars == 3,
               "낮은 기록은 덮지 않음")

        let better = DailyResult(outcome: .won, score: 5_000, time: 10, moves: 5,
                                 met: [true, true, true])
        state.record(challengeID: "game.klondike#0", result: better)
        expect(state.result(challengeID: "game.klondike#0")?.score == 5_000,
               "같은 별이면 높은 점수 유지")

        let empty = CollectionState().progress(for: klondike)
        expect(empty.stars == 0 && empty.crowns == 0 && empty.xp == 0, "빈 컬렉션 0%")
    }

    private static func checkCollectionFlow() {
        let controller = GameController()
        let id = "game.klondike#0"
        guard let entry = CollectionCatalog.challenge(id: id) else {
            expect(false, "컬렉션 도전 조회")
            return
        }

        controller.startCollectionChallenge(id: id)
        expect(controller.activeChallenge?.mode == .collection, "컬렉션 도전 시작")
        expect(controller.activeChallenge?.id == id, "컬렉션 도전 id 유지")
        expect(controller.game.seed == entry.challenge.seed, "컬렉션 고정 시드")
        expect(controller.game.options == entry.challenge.options, "컬렉션 옵션 적용")
        expect(controller.activeChallengeInfo?.mode == .collection, "컬렉션 배너")
        expect(controller.activeChallengeInfo?.goals == entry.challenge.goals, "배너 목표 일치")
        expect(controller.activeChallengeInfo?.difficultyTier == entry.challenge.tier,
               "배너 난이도 일치")
        expect(controller.activeChallengeInfo?.labelKey == "collection.attempt", "배너 라벨")
        expect(controller.activeChallengeInfo?.title.contains(L(entry.collection.titleKey)) == true,
               "배너 제목에 컬렉션 이름")

        controller.startCollectionChallenge(id: id)
        expect(controller.activeChallenge?.id == id, "진행 중 도전 유지")

        controller.newGame(kind: .klondike)
        expect(controller.activeChallenge == nil, "나가면 도전 해제")
        expect(controller.collectionResult(challengeID: id) == nil, "나가기는 기록하지 않음")

        controller.startCollectionChallenge(id: id)
        clear(controller.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)

        expect(controller.game.status == .won, "컬렉션 승리 판정")
        let recorded = controller.collectionResult(challengeID: id)
        expect(recorded?.outcome == .won, "컬렉션 승리 기록")
        expect(controller.collectionProgress(id: "game.klondike")?.crowns == 1, "왕관 1개")
        expect(controller.collectionProgress(id: "game.klondike")?.stars == (recorded?.stars ?? -1),
               "별 누적")
        expect(controller.lastChallengeSummary?.mode == .collection, "컬렉션 결과 요약")
        expect(controller.lastChallengeSummary?.labelKey == "collection.attempt",
               "결과 요약 라벨")
        expect(controller.activeChallenge == nil, "승리 후 도전 종료")
        expect(controller.totalStars
               == controller.dailyState.totalStars + controller.collectionState.totalStars
               + controller.weeklyState.totalStars + controller.seasonState.totalStars
               + controller.albumState.stars + controller.puzzleState.totalStars,
               "별 클럽 총합에 컬렉션 포함")

        expect(controller.showWin, "컬렉션 결과 패널 표시")
        controller.returnToChallengeList()
        expect(controller.showCollections, "컬렉션 결과에서 컬렉션 목록으로 복귀")
        expect(controller.collectionReturnID == "game.klondike",
               "복귀 시 마지막 컬렉션 상세 유지", controller.collectionReturnID ?? "nil")
        expect(!controller.showWin && !controller.showLost, "컬렉션 결과 패널 닫힘")

        controller.startCollectionChallenge(id: "mixed.xbox20#0")
        expect(controller.activeChallenge == nil, "잠긴 컬렉션은 시작하지 않음")

        var rich = CollectionState()
        for index in 0..<30 {
            rich.record(challengeID: "test#\(index)", result: result(stars: 3))
        }
        controller.restoreProgress(stats: Stats(),
                                   daily: DailyState(),
                                   collections: rich,
                                   achievements: AchievementState())
        expect(controller.starLevel >= 8, "별 90개는 레벨 8 이상", "\(controller.starLevel)")
        expect(controller.isCollectionUnlocked(id: "mixed.xbox20"), "레벨 8이면 Xbox 컬렉션 해금")
        controller.startCollectionChallenge(id: "mixed.xbox20#0")
        expect(controller.activeChallenge?.mode == .collection, "해금 후 컬렉션 시작")
        controller.newGame(kind: .klondike)
    }

    private static func checkCollectionPersistence() {
        expect((try? JSONDecoder().decode(CollectionState.self, from: Data("{}".utf8))) != nil,
               "빈 collections.json 허용")
        expect((try? JSONDecoder().decode(CollectionState.self,
                                          from: Data("{}".utf8)))?.totalStars == 0,
               "빈 collections.json 별 0")

        let json = #"{"results":{"game.klondike#0":{"outcome":"won","score":900,"time":120,"moves":40,"met":[true,true,false]}}}"#
        if let data = json.data(using: .utf8),
           let state = try? JSONDecoder().decode(CollectionState.self, from: data) {
            expect(state.result(challengeID: "game.klondike#0")?.stars == 2,
                   "collections.json 읽기")
            expect(state.totalCrowns == 1, "collections.json 왕관")
        } else {
            expect(false, "collections.json 디코딩")
        }

        let controller = GameController()
        let id = "game.spider#2"
        controller.startCollectionChallenge(id: id)
        controller.saveNow()
        let restored = GameController()
        expect(restored.activeChallenge?.mode == .collection,
               "진행 중 컬렉션 복원")
        expect(restored.activeChallenge?.id == id, "복원된 컬렉션 도전 id")
        restored.newGame(kind: .klondike)

        // 컬렉션 별은 저장 파일에 남고, 초기화하면 사라진다.
        var state = CollectionState()
        state.record(challengeID: id, result: result(stars: 3))
        controller.restoreProgress(stats: Stats(), daily: DailyState(),
                                   collections: state, achievements: AchievementState())
        expect(controller.collectionState.totalStars == 3, "컬렉션 저장 반영")
        controller.resetProgress()
        expect(controller.collectionState.totalStars == 0, "진행 초기화가 컬렉션도 지움")
    }

    // MARK: v0.6·v0.7 주간·시즌·앨범·퍼즐·랭크

    private static func checkWeekly() {
        let week = "2026-03-16" // 월요일
        expect(WeekClock.start(day: week) == week, "주 시작일 월요일",
               WeekClock.start(day: week))
        expect(WeekClock.start(day: "2026-03-22") == week, "일요일도 같은 주")
        expect(WeekClock.end(start: week) == "2026-03-22", "주 종료일 일요일",
               WeekClock.end(start: week))
        expect(WeekClock.days(start: week).count == 7, "한 주 7일")
        expect(!WeekClock.rangeDisplay(start: week).isEmpty, "주 범위 표시")

        let plan = WeeklyPlan.make(weekStart: week)
        expect(plan == WeeklyPlan.make(weekStart: week), "주간 계획 고정")
        expect(plan.stages.count == 5, "주간 5단계")
        expect(Set(plan.stages.map(\.kind)).count == 5, "주간 단계마다 다른 게임")
        expect(plan.stages.last?.isBoss == true, "마지막 단계가 보스")
        expect(plan.stages.allSatisfy { (0...3).contains($0.tier) }, "주간 난이도 0~3")
        expect(plan.stages.allSatisfy { $0.goals.count == 3 && $0.goals.first == .win },
               "주간 목표 3개")
        expect(plan != WeeklyPlan.make(weekStart: "2026-03-23"), "주마다 다른 계획")

        let seedsByKind = Dictionary(uniqueKeysWithValues: GameKind.allCases.map { kind in
            (kind, Set(CollectionCatalog.all.flatMap(\.challenges)
                .filter { $0.kind == kind }.map(\.seed)))
        })
        expect(plan.stages.allSatisfy { seedsByKind[$0.kind]?.contains($0.seed) == true },
               "주간은 검증된 컬렉션 시드 사용")

        let stageID = WeeklyPlan.stageID(weekStart: week, stage: 2)
        expect(WeeklyPlan.parseStageID(stageID)?.weekStart == week
               && WeeklyPlan.parseStageID(stageID)?.stage == 2, "주간 단계 id 왕복")
        expect(WeeklyPlan.parseStageID("bad") == nil, "잘못된 주간 id")

        var state = WeeklyState()
        var run = state.ensureRun(weekStart: week)
        expect(run.lives == 2 && run.stage == 0, "원정대 초기 목숨·단계")
        run = state.record(weekStart: week, stage: 0, result: result(stars: 3))
        expect(run.stage == 1 && run.stageStars == 1, "1단계 승리 → 다음 단계")
        run = state.record(weekStart: week, stage: 1, result: result(stars: 0, outcome: .lost))
        expect(run.lives == 1 && run.stage == 1, "패배 시 목숨 감소·단계 유지")
        run = state.record(weekStart: week, stage: 1, result: result(stars: 0, outcome: .lost))
        expect(run.failed && run.lives == 0, "목숨 0이면 실패")
        run = state.restart(weekStart: week)
        expect(run.stage == 0 && run.lives == 2 && !run.failed && run.results.isEmpty,
               "실패한 주 재시작")
        for stage in 0..<5 {
            run = state.record(weekStart: week, stage: stage, result: result(stars: 3))
        }
        expect(run.completed && run.chestStars == 3, "완주 시 상자 별 3",
               "\(run.chestStars)")
        expect(run.stars == 5 + 3, "원정대 별 합계", "\(run.stars)")
        expect(state.restart(weekStart: week).completed, "완주한 주는 재시작 불가")
        expect(state.stars(inMonthOf: week) == 8, "이번 달 주간 별",
               "\(state.stars(inMonthOf: week))")
        expect(state.stars(inMonthOf: "2026-04-01") == 0, "다른 달 주간 별 0")
        expect(state.record(weekStart: "2026-03-23", stage: 0,
                            result: result(stars: 3)).stage == 1, "다른 주는 독립")
    }

    private static func checkSeason() {
        expect(SeasonPlan.tiers.count == 6, "시즌 6단계")
        expect(SeasonPlan.tiers.map(\.xp) == SeasonPlan.tiers.map(\.xp).sorted(),
               "시즌 XP 오름차순")
        expect(SeasonPlan.reached(0) == 0, "시즌 XP 0")
        expect(SeasonPlan.reached(40) == 1, "시즌 XP 40")
        expect(SeasonPlan.reached(550) == 6, "시즌 XP 최고")
        expect(SeasonPlan.next(after: 0)?.index == 0, "다음 시즌 단계")
        expect(SeasonPlan.next(after: 550) == nil, "시즌 마지막")

        var season = SeasonState()
        let month = "2026-03-01"
        expect(season.bonusStars(month: month) == 0, "시즌 초기 보너스 0")
        expect(season.claim(month: month, tier: 0), "시즌 1단계 수령")
        expect(!season.claim(month: month, tier: 0), "같은 단계 중복 수령 불가")
        expect(season.bonusStars(month: month) == SeasonPlan.tiers[0].stars,
               "시즌 보너스 별")
        expect(season.bonusStars(month: "2026-04-01") == 0, "다른 달 시즌 독립")
        expect(!season.claim(month: month, tier: 99), "없는 단계 수령 불가")
        expect(season.totalStars == SeasonPlan.tiers[0].stars, "시즌 총 별")
        expect(season.claimedCount(month: month) == 1, "시즌 수령 수")
    }

    private static func checkAlbum() {
        expect(AlbumCatalog.order.count == 52, "앨범 52장")
        expect(Set(AlbumCatalog.order.map(\.id)).count == 52, "앨범 카드 중복 없음")
        for suit in Suit.allCases {
            expect(AlbumCatalog.order.filter { $0.suit == suit }.count == 13,
                   "\(suit.rawValue) 무늬 13장")
            expect(AlbumCatalog.cards(for: suit).map(\.rank) == Rank.allCases,
                   "\(suit.rawValue) 무늬 카드 정렬")
        }
        expect(AlbumCard(id: "3|1")?.suit == .spades, "앨범 카드 id 해석")

        var album = AlbumState()
        expect(album.collected == 0 && !album.complete, "앨범 초기")
        let first = album.unlockNext()
        expect(first == AlbumCatalog.order.first, "앨범 첫 카드 순서")
        expect(album.collected == 1 && album.isCollected(AlbumCatalog.order[0]),
               "앨범 카드 수집 기록")
        expect(!album.isCollected(AlbumCatalog.order[1]), "다음 카드는 미수집")
        expect(album.stars == 0, "무늬 미완성 별 0")
        while album.unlockNext() != nil {}
        expect(album.complete && album.collected == 52, "앨범 52장 완성")
        expect(album.stars == 4 + 3, "앨범 별 4+3", "\(album.stars)")
        expect(album.unlockNext() == nil, "완성 후 더 열지 않음")
        expect(Suit.allCases.allSatisfy { album.count(for: $0) == 13 }, "무늬별 13장 수집")
    }

    private static func checkPuzzles() {
        expect(PuzzleCatalog.all.count == 15, "퍼즐 15개")
        expect(Set(PuzzleCatalog.all.map(\.id)).count == 15, "퍼즐 id 중복 없음")
        expect(GameKind.core.allSatisfy { PuzzleCatalog.puzzles(for: $0).count == 3 },
               "게임당 퍼즐 3개")
        expect(PuzzleCatalog.all.allSatisfy {
            $0.goals.count == 3 && $0.goals[0] == .win && $0.goals[2] == .noHint
        }, "퍼즐 목표 승리+기준+힌트 없이")
        expect(PuzzleCatalog.all.allSatisfy { $0.parMoves > 0 }, "퍼즐 기준 이동 수")
        expect(PuzzleCatalog.puzzle(id: "puzzle.klondike#0")?.kind == .klondike, "퍼즐 조회")
        expect(!PuzzleCatalog.all[0].name.isEmpty, "퍼즐 이름")
        for puzzle in PuzzleCatalog.all {
            let verified = CollectionCatalog.challenge(
                id: "game.\(puzzle.kind.rawValue)#\(puzzle.number - 1)")
            expect(verified?.challenge.seed == puzzle.seed,
                   "퍼즐은 검증된 시드 사용", puzzle.id)
        }

        var state = PuzzleState()
        let id = "puzzle.klondike#0"
        state.record(puzzleID: id, result: DailyResult(outcome: .won, score: 500,
                                                       time: 100, moves: 90,
                                                       met: [true, false, false]))
        expect(state.solvedCount == 1 && state.parCount == 0, "퍼즐 해결 기록")
        state.record(puzzleID: id, result: DailyResult(outcome: .won, score: 500,
                                                       time: 100, moves: 80,
                                                       met: [true, true, false]))
        expect(state.parCount == 1, "퍼즐 기준 달성 기록")
        state.record(puzzleID: id, result: DailyResult(outcome: .won, score: 400,
                                                       time: 100, moves: 95,
                                                       met: [true, false, false]))
        expect(state.parCount == 1, "퍼즐 최고 기록 유지")
        expect(state.totalStars == 2, "퍼즐 별 합계")
    }

    private static func checkRanks() {
        expect(GameRank.level(wins: 0) == 0, "랭크 0승")
        expect(GameRank.level(wins: 3) == 1, "랭크 3승")
        expect(GameRank.level(wins: 50) == GameRank.maxLevel, "랭크 최고")
        expect(GameRank.level(wins: 999) == GameRank.maxLevel, "랭크 상한")
        expect(GameRank.winsToNext(0)?.remaining == 3, "다음 랭크까지 3승")
        expect(GameRank.winsToNext(50) == nil, "최고 랭크 다음 없음")
        var titlesOK = true
        for level in 0...GameRank.maxLevel
        where L(GameRank.titleKey(level)) == GameRank.titleKey(level) {
            titlesOK = false
        }
        expect(titlesOK, "랭크 이름 번역")
        expect(Suit.allCases.allSatisfy { L($0.nameKey) != $0.nameKey }, "무늬 이름 번역")
        expect(JourneyTab.allCases.allSatisfy { L($0.titleKey) != $0.titleKey },
               "여정 탭 이름 번역")
    }

    private static func checkJourneyFlow() {
        let controller = GameController()
        controller.restoreProgress(stats: Stats(), daily: DailyState(),
                                   achievements: AchievementState())
        controller.newGame(kind: .klondike)

        // 주간 단계 시작
        let week = controller.currentWeekStart
        let plan = controller.weeklyPlan
        controller.startWeeklyStage()
        expect(controller.activeChallenge?.mode == .weekly, "주간 단계 시작")
        expect(controller.activeChallenge?.id
               == WeeklyPlan.stageID(weekStart: week, stage: 0), "주간 단계 id")
        let stage = plan.stages[0]
        expect(controller.game.seed == stage.seed, "주간 고정 시드")
        expect(controller.game.options == stage.options, "주간 옵션 적용")
        expect(controller.activeChallengeInfo?.labelKey == "weekly.attempt",
               "주간 배너 라벨")
        expect(controller.activeChallengeInfo?.goals == stage.goals, "주간 배너 목표")
        expect(!controller.showJourney, "주간 시작 시 시트 닫힘")
        expect(controller.activePlayInfo?.mode == .weekly
               && controller.activePlayInfo?.chipTitle == LF("play.now.weekly", 1),
               "칩: 주간 단계 표시")
        controller.openActivePlayHub()
        expect(controller.showJourney && controller.journeyTab == .weekly,
               "칩: 주간 목록 열기")
        controller.resumeActivePlay()
        expect(!controller.showJourney && controller.activeChallenge?.mode == .weekly,
               "칩: 목록 닫고 판으로")
        controller.resumeActivePlay()
        expect(controller.showJourney && controller.journeyTab == .weekly,
               "칩: 판 위에서 주간 목록 열기")
        controller.resumeActivePlay()
        controller.newGame(kind: .klondike)
        controller.startCollectionChallenge(id: "game.klondike#0")
        expect(controller.activePlayInfo?.mode == .collection
               && controller.activePlayInfo?.chipTitle == L("play.now.collection"),
               "칩: 컬렉션 표시")
        controller.resumeActivePlay()
        expect(controller.showCollections, "칩: 컬렉션 목록 열기")
        controller.resumeActivePlay()
        expect(!controller.showCollections, "칩: 컬렉션 목록 닫고 판으로")

        // 퍼즐: 클론다이크 고정 판을 이겨 기록·앨범 카드까지 확인
        guard let puzzle = PuzzleCatalog.puzzle(id: "puzzle.klondike#0") else {
            expect(false, "퍼즐 조회")
            return
        }
        controller.startPuzzle(id: puzzle.id)
        expect(controller.activeChallenge?.mode == .puzzle, "퍼즐 시작")
        expect(controller.activeChallenge?.id == puzzle.id, "퍼즐 id 유지")
        expect(controller.game.seed == puzzle.seed, "퍼즐 고정 시드")
        expect(controller.activeChallengeInfo?.goals == puzzle.goals, "퍼즐 목표")
        expect(controller.activeChallengeInfo?.labelKey == "puzzle.attempt", "퍼즐 배너 라벨")
        clear(controller.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.status == .won, "퍼즐 승리 판정")
        expect(controller.puzzleState.result(id: puzzle.id)?.outcome == .won,
               "퍼즐 결과 기록")
        expect(controller.lastChallengeSummary?.mode == .puzzle, "퍼즐 결과 요약")
        expect(controller.lastChallengeSummary?.puzzlePar == puzzle.parMoves,
               "퍼즐 기준 이동 수 요약")
        expect(controller.lastAlbumCard != nil, "승리 시 앨범 카드 획득")
        controller.returnToChallengeList()
        expect(controller.showJourney && controller.journeyTab == .puzzles,
               "퍼즐 결과에서 퍼즐 랩으로 복귀")

        // 여정 별 합계 반영
        var weekly = WeeklyState()
        _ = weekly.record(weekStart: week, stage: 0, result: result(stars: 3))
        controller.restoreProgress(stats: Stats(), daily: DailyState(),
                                   achievements: AchievementState(),
                                   weekly: weekly, album: AlbumState())
        expect(controller.totalStars == weekly.totalStars + controller.albumState.stars,
               "여정 별이 총합에 반영", "\(controller.totalStars)")
        expect(controller.weeklyStars == 1 && controller.albumStars == 0,
               "주간·앨범 별 계산")
        expect(!controller.canClaimSeasonTier(SeasonPlan.tiers[0]),
               "XP 부족 시 시즌 보상 잠김")

        // 이번 달 일일 별로 시즌 XP를 채우고 보상 수령
        var daily = DailyState()
        let monthStart = controller.seasonMonthStart
        for offset in 0..<5 {
            let day = DailyClock.offset(monthStart, by: offset)
            for kind in GameKind.allCases {
                daily.recordDaily(day: day, kind: kind, result: result(stars: 3))
            }
        }
        controller.restoreProgress(stats: Stats(), daily: daily,
                                   achievements: AchievementState())
        expect(controller.currentSeasonXP >= SeasonPlan.tiers[0].xp, "시즌 XP 누적",
               "\(controller.currentSeasonXP)")
        expect(controller.canClaimSeasonTier(SeasonPlan.tiers[0]), "시즌 1단계 수령 가능")
        controller.claimSeasonTier(SeasonPlan.tiers[0])
        expect(controller.isSeasonTierClaimed(SeasonPlan.tiers[0]), "시즌 1단계 수령")
        expect(!controller.canClaimSeasonTier(SeasonPlan.tiers[0]), "같은 단계 재수령 불가")
        expect(controller.seasonBonusStars == SeasonPlan.tiers[0].stars,
               "시즌 보너스 별 반영")
    }

    // MARK: 무한 등반
    private static func checkClimbFlow() {
        // 로테이션·난이도
        expect(ClimbPlan.games.count == 5, "등반: 5게임 로테이션")
        for stage in 0..<5 {
            expect(ClimbPlan.kind(lap: 1, stage: stage) == ClimbPlan.games[stage],
                   "등반: 1랩 \(stage + 1)단계")
        }
        expect(ClimbPlan.kind(lap: 2, stage: 0) == .freeCell, "등반: 랩 상승 로테이션")
        expect(ClimbPlan.lap(forWins: 0) == 1 && ClimbPlan.lap(forWins: 4) == 1
               && ClimbPlan.lap(forWins: 5) == 2, "등반: 5승마다 랩")
        expect(ClimbPlan.options(lap: 3, kind: .klondike).klondikeDraw == 3,
               "등반: 3랩 클론다이크 3장")
        expect(ClimbPlan.options(lap: 2, kind: .spider).spiderSuits == 2,
               "등반: 2랩 스파이더 2무늬")
        expect(ClimbPlan.options(lap: 5, kind: .spider).spiderSuits == 4,
               "등반: 5랩 스파이더 4무늬")

        // 시드·유물 오퍼
        let seed = ClimbPlan.seed(runSeed: 7, lap: 1, stage: 0, attempt: 0)
        expect(seed == ClimbPlan.seed(runSeed: 7, lap: 1, stage: 0, attempt: 0),
               "등반: 같은 조건 같은 시드")
        expect(seed != ClimbPlan.seed(runSeed: 7, lap: 1, stage: 0, attempt: 1),
               "등반: 재시도 시드 분리")
        expect(ClimbPlan.dailySeed(day: "2026-12-05") == ClimbPlan.dailySeed(day: "2026-12-05"),
               "등반: 일일 시드 고정")
        let offer = ClimbPlan.relicOffer(seed: 99)
        expect(offer.count == ClimbPlan.offerCount, "등반: 유물 3개 제안")
        expect(Set(offer).count == offer.count, "등반: 유물 중복 없음")

        // 점수
        expect(ClimbPlan.stageScore(base: 100, seconds: 100, flawless: true,
                                    lives: 3, lap: 1, relics: []) == 230,
               "등반: 단계 점수 계산")
        expect(ClimbPlan.stageScore(base: 100, seconds: 100, flawless: true,
                                    lives: 3, lap: 1, relics: [.crown, .crown]) == 276,
               "등반: 왕관 점수 배수")
        expect(ClimbPlan.stageScore(base: 0, seconds: 400, flawless: false,
                                    lives: 0, lap: 1, relics: [.coin]) == 20,
               "등반: 금화 고정 점수")

        // 승리·패배·유물
        var run = ClimbRun.make(seed: 7)
        run.applyWin(base: 100, seconds: 100)
        expect(run.wins == 1 && run.stage == 1 && run.lap == 1 && run.attempt == 0,
               "등반: 승리 진행")
        expect(run.score == 230, "등반: 승리 점수 누적")
        expect(run.stageUndo == run.undoBudget && run.stageHint == run.hintBudget,
               "등반: 승리 후 예산 회복")

        var losing = ClimbRun.make(seed: 8)
        losing.applyLoss()
        expect(losing.lives == 2 && losing.attempt == 1, "등반: 패배 목숨 감소")
        losing.applyLoss()
        losing.applyLoss()
        expect(!losing.active && losing.lives == 0, "등반: 목숨 0 런 종료")

        var mirrored = ClimbRun.make(seed: 9)
        mirrored.takeRelic(.mirror)
        mirrored.applyLoss()
        expect(mirrored.lives == 3 && mirrored.relics.isEmpty && mirrored.attempt == 1,
               "등반: 거울이 목숨 대신 소모")

        var charming = ClimbRun.make(seed: 10)
        charming.takeRelic(.charm)
        expect(charming.maxLives == 4 && charming.lives == 4, "등반: 부적 목숨 증가")

        var undoRun = ClimbRun.make(seed: 11)
        undoRun.spendUndo()
        expect(undoRun.stageUndo == 1 && undoRun.usedUndo, "등반: 되돌리기 예산")

        var record = ClimbRecord()
        record.absorb(run)
        expect(record.bestScore == run.score && record.bestWins == 1
               && record.totalRuns == 1, "등반: 기록 반영")

        // 컨트롤러 시작·일시정지·재개·포기
        let controller = GameController()
        controller.startClimb(daily: false)
        expect(controller.isClimbing, "등반: 자유 등반 시작")
        expect(controller.climbRun?.kind == .klondike, "등반: 첫 단계 클론다이크")
        controller.pauseClimb()
        expect(!controller.isClimbing && controller.climbRun?.paused == true,
               "등반: 일시정지")
        expect(controller.activePlayInfo?.mode == .climb
               && controller.activePlayInfo?.paused == true,
               "칩: 일시정지 등반 표시")
        controller.resumeActivePlay()
        expect(controller.isClimbing && !controller.showJourney, "칩: 일시정지 등반 재개")
        controller.openJourney(.weekly)
        controller.resumeActivePlay()
        expect(controller.isClimbing && !controller.showJourney,
               "칩: 진행 중 등반은 시트만 닫기")
        controller.startClimb(daily: true)
        expect(controller.climbRun?.daily == controller.today, "등반: 일일 등반 날짜")
        controller.abandonClimb()
        expect(controller.climbRun == nil, "등반: 포기")
        controller.resumeActivePlay()
        expect(controller.showJourney && controller.journeyTab == .weekly,
               "칩: 진행 없으면 모험 열기")
    }

    private static func checkChallengePersistence() {
        let game = GameFactory.make(kind: .freeCell, seed: 5)
        let saved = SavedGame(snapshot: game.snapshot(), elapsed: 12,
                              challenge: nil, usedUndo: nil, usedHint: nil)
        if let data = try? JSONEncoder().encode(saved),
           let raw = try? JSONSerialization.jsonObject(with: data),
           var object = raw as? [String: Any] {
            object.removeValue(forKey: "challenge")
            object.removeValue(forKey: "usedUndo")
            object.removeValue(forKey: "usedHint")
            if let legacy = try? JSONSerialization.data(withJSONObject: object),
               let decoded = try? JSONDecoder().decode(SavedGame.self, from: legacy) {
                expect(decoded.challenge == nil && decoded.usedUndo == nil && decoded.usedHint == nil,
                       "이전 save.json 호환")
                expect(decoded.elapsed == 12 && decoded.snapshot.kind == .freeCell,
                       "이전 save.json 값 유지")
            } else {
                expect(false, "이전 save.json 디코딩")
            }
        } else {
            expect(false, "save.json 준비")
        }

        let dailyJSON = #"{"daily":{"2026-01-01|klondike":{"outcome":"won","score":900,"time":120,"moves":40,"met":[true,true,false]}}}"#
        if let data = dailyJSON.data(using: .utf8),
           let state = try? JSONDecoder().decode(DailyState.self, from: data) {
            expect(state.dailyResult(day: "2026-01-01", kind: .klondike)?.stars == 2,
                   "daily.json 읽기")
            expect(state.events.isEmpty, "events 키 없음 허용")
        } else {
            expect(false, "daily.json 디코딩")
        }
        expect((try? JSONDecoder().decode(DailyState.self, from: Data("{}".utf8))) != nil,
               "빈 daily.json 허용")
        expect((try? JSONDecoder().decode(AchievementState.self,
                                          from: Data(#"{"cleanWins":4}"#.utf8)))?.cleanWins == 4,
               "achievements.json 읽기")
        expect((try? JSONDecoder().decode(AchievementState.self,
                                          from: Data("{}".utf8)))?.cleanWins == 0,
               "빈 achievements.json 허용")

        let controller = GameController()
        // 앞선 검사가 이번 달 날짜를 채우므로, 창의 첫날(두 달 전 1일)을 쓴다.
        let day = controller.dailyWindowStart
        controller.startDaily(kind: .spider, day: day)
        controller.saveNow()
        let restored = GameController()
        expect(restored.activeChallenge?.mode == .daily &&
               restored.activeChallenge?.id == day &&
               restored.activeChallenge?.gameKind == .spider,
               "진행 중 도전 복원", restored.activeChallenge?.id ?? "nil")
        expect(restored.activeChallenge?.ranked == true, "순위전 상태 복원")
        restored.newGame(kind: .klondike)
    }

    // MARK: v0.4.7 카드 그림(모서리 인덱스·스페이드·클럽 이음매)

    private static func checkCardArt() {
        // 1) 무늬는 **한 번에 채우는** 경로여야 한다. 머리·줄기를 따로 채우면
        //    실제 창(타일 래스터화)에서 경계에 밝은 틈이 생겨 "핍 둘레 둥근 테두리"처럼 보였다.
        //    v0.7.3까지는 불리언 합집합으로 하위 경로를 1개로 만들었지만, 합집합은
        //    배율에 따라 미세한 구멍을 남겼다. 지금은 도형을 넉넉히 겹쳐 넣은 **다중 하위 경로**를
        //    한 번에 채우고, 아래 배율별 래스터화 검사로 구멍 0·한 덩어리를 확인한다.
        for (suit, name) in [(Suit.spades, "스페이드"), (.clubs, "클럽")] {
            guard let path = SuitArt.paths[suit] else {
                expect(false, "\(name) 경로 생성")
                continue
            }
            var moves = 0
            path.cgPath.applyWithBlock { element in
                if element.pointee.type == .moveToPoint { moves += 1 }
            }
            expect(moves >= 1 && !path.isEmpty, "\(name) 경로 생성", "하위 경로 \(moves)개")

            // 1b) 실제 크기(인덱스 9px, 핍 10·14·20px)에서도 머리와 줄기 사이가
            //     벌어지지 않고 한 덩어리로 채워져야 한다.
            for size in [CGFloat(9), 10, 14, 20] {
                let renderer = ImageRenderer(content: SuitProbe(suit: suit, size: size, scale: 8))
                guard let image = renderer.cgImage, let px = grayPixels(image) else {
                    expect(false, "\(name) \(Int(size))px 렌더")
                    continue
                }
                let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                expect(blobs.count == 1, "\(name) \(Int(size))px 한 덩어리",
                       "덩어리 \(blobs.count)개")
            }
        }

        // 실제 창처럼 논리 크기는 그대로 두고 화면 배율만 바꿔 래스터화한다.
        // 배율이 1이 아닌 화면(확대/축소 표시)에서 핍 가운데 흰 홈이 생기던 문제를 잡는다.
        for suit in [Suit.clubs, .spades] {
            for size in [CGFloat(9), 10, 14, 16, 20, 22, 28, 40] {
                for device in [CGFloat(1), 1.5, 2, 2.25, 2.5, 2.6, 3] {
                    let renderer = ImageRenderer(content: SuitProbe(suit: suit, size: size, scale: 1))
                    renderer.scale = device
                    guard let image = renderer.cgImage, let px = grayPixels(image) else {
                        expect(false, "\(suit.rawValue) \(Int(size))px \(device)x 렌더")
                        continue
                    }
                    let holes = enclosedWhite(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                    let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                    if holes > 0, let spot = enclosedWhitePoint(px) {
                        // 실패 원인을 바로 찾을 수 있게 첫 구멍 좌표를 남긴다.
                        print("PROBEHOLE \(suit.rawValue) \(size)px \(device)x -> \(spot.0),\(spot.1) of \(image.width)x\(image.height)")
                    }
                    expect(holes == 0 && blobs.count == 1,
                           "\(suit.rawValue) \(Int(size))px \(device)x 한 덩어리·구멍 없음",
                           "구멍 \(holes)개 · 덩어리 \(blobs.count)개")
                }
            }
        }

        // 2) 모서리 인덱스 무늬와 가장 가까운 핍이 한 덩어리로 붙지 않아야 한다.
        //    예전 12pt·(12,28) 배치는 4·7·8의 첫 핍과 겹쳐 "핍 옆 둥근 혹"이 생겼다.
        let scale: CGFloat = 4
        for (rank, name) in [(Rank.four, "4"), (.seven, "7"), (.eight, "8"), (.ten, "10")] {
            let renderer = ImageRenderer(content: CardFaceProbe(rank: rank, suit: .spades, scale: scale))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "\(name)♠ 카드 렌더")
                continue
            }
            // ImageRenderer는 화면 배율(2x)로 그리므로, 디자인 좌표 → 픽셀 배율을 이미지에서 구한다.
            let u = CGFloat(image.width) / Metrics.cardW
            func unit(_ value: CGFloat) -> Int { Int((value * u).rounded()) }
            let tl = darkBlobs(px, x0: 0, y0: unit(21), x1: unit(36), y1: unit(30))
            expect(tl.count == 2, "\(name)♠ 왼쪽 위 인덱스·핍 분리",
                   "덩어리 \(tl.count)개 \(tl)")
            let br = darkBlobs(px, x0: unit(52), y0: unit(80), x1: unit(80), y1: unit(90))
            expect(br.count == 2, "\(name)♠ 오른쪽 아래 인덱스·핍 분리",
                   "덩어리 \(br.count)개 \(br)")
        }

        // 3) 핍끼리 겹치지 않아야 한다. 9·10은 예전 배치(30pt 간격·16pt 핍)에서
        //    가운데 열이 양쪽 열과 6px 겹쳐 한 덩어리로 보였다.
        let rect = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)
        for value in 1...10 {
            guard let rank = Rank(rawValue: value) else { continue }
            let layout = pipLayout(rank: rank, in: rect)
            guard layout.centers.count > 1 else { continue }
            var closest = CGFloat.greatestFiniteMagnitude
            for i in layout.centers.indices {
                for j in layout.centers.indices where j > i {
                    let dx = layout.centers[i].x - layout.centers[j].x
                    let dy = layout.centers[i].y - layout.centers[j].y
                    closest = min(closest, (dx * dx + dy * dy).squareRoot())
                }
            }
            // 중심 거리만 보면 7·8의 대각 배치(14, 15)가 20pt 핍에서 통과해 버린다.
            // 실제 겹침은 두 핍의 가로·세로 간격이 모두 핍 크기보다 작을 때 생긴다.
            var overlapping = false
            for i in layout.centers.indices {
                for j in layout.centers.indices where j > i {
                    let dx = abs(layout.centers[i].x - layout.centers[j].x)
                    let dy = abs(layout.centers[i].y - layout.centers[j].y)
                    if dx < layout.size && dy < layout.size { overlapping = true }
                }
            }
            expect(!overlapping, "\(value) 핍끼리 겹치지 않음",
                   "가장 가까운 중심 \(Int(closest))px · 핍 \(Int(layout.size))px")
        }

        // 4) 다이아몬드는 원이 아니라 마름모로 보여야 한다.
        //    예전에는 4점 smoothClosedPath(제어점이 꼭짓점)라 거의 원(면적비 ≈0.78)으로
        //    그려져, 모든 ♦ 카드의 핍·모서리 무늬가 "동그라미"로 보였다.
        for size in [CGFloat(9), 14, 22, 28] {
            let renderer = ImageRenderer(content: SuitProbe(suit: .diamonds, size: size, scale: 8))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "다이아몬드 \(Int(size))px 렌더")
                continue
            }
            let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
            expect(blobs.count == 1, "다이아몬드 \(Int(size))px 한 덩어리",
                   "덩어리 \(blobs.count)개")
            guard let blob = blobs.first else { continue }
            let box = CGFloat((blob.maxX - blob.minX + 1) * (blob.maxY - blob.minY + 1))
            let ratio = CGFloat(blob.count) / box
            // 원은 0.785, 마름모는 0.5. 곡선을 조금 넣어도 0.6을 넘으면 원에 가깝다.
            expect(ratio < 0.60, "다이아몬드 \(Int(size))px 마름모 모양",
                   String(format: "면적비 %.3f", ratio))
        }

        // 5) 하트는 위 가장자리 가운데가 파여야 한다. 예전처럼 곡선이 뭉개져
        //    "동그란 덩어리"로 보이면 이 검사가 실패한다.
        for size in [CGFloat(9), 14, 20] {
            let renderer = ImageRenderer(content: SuitProbe(suit: .hearts, size: size, scale: 8))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "하트 \(Int(size))px 렌더")
                continue
            }
            let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
            expect(blobs.count == 1, "하트 \(Int(size))px 한 덩어리", "덩어리 \(blobs.count)개")
            guard let blob = blobs.first else { continue }
            let h = blob.maxY - blob.minY + 1, w = blob.maxX - blob.minX + 1
            let y = blob.minY + Int(Double(h) * 0.16)
            let cx = (blob.minX + blob.maxX) / 2
            let center = px.data[y * px.w + cx]
            let left = px.data[y * px.w + blob.minX + Int(Double(w) * 0.22)]
            let right = px.data[y * px.w + blob.minX + Int(Double(w) * 0.78)]
            expect(center > 200 && left < 100 && right < 100,
                   "하트 \(Int(size))px 위 가운데 파임",
                   "가운데 \(center) · 좌 \(left) · 우 \(right)")
        }

        // 6) 핍 안쪽에 닫힌 흰 구멍(링)이 없어야 한다. 머리·줄기 합집합이
        //    구멍 난 경로가 되면 작은 크기에서 "핍 가운데 둥근 테두리"로 보였다.
        for suit in Suit.allCases {
            let suitName = ["s": "스페이드", "h": "하트", "c": "클럽", "d": "다이아몬드"][suit.rawValue] ?? suit.rawValue
            for size in [CGFloat(9), 14, 20] {
                let renderer = ImageRenderer(content: SuitProbe(suit: suit, size: size, scale: 8))
                guard let image = renderer.cgImage, let px = grayPixels(image) else {
                    expect(false, "\(suitName) \(Int(size))px 렌더")
                    continue
                }
                let holes = enclosedWhite(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                expect(holes == 0, "\(suitName) \(Int(size))px 닫힌 구멍 없음",
                       "구멍 \(holes)개")
            }
        }

        // 7) 4♦ 실제 카드: 핍의 **아래-안쪽 변 밖**에 잉크가 남으면 안 된다.
        //    실제 창에서 상단 두 핍의 안쪽(카드 중심 쪽) 아래 모서리에 세로 막대가
        //    붙었다. 여분 잉크는 핍 bbox를 0.5pt 넘어 x·y 37.5까지 차 있었고,
        //    위는 꼭짓점에서 45° 쐐기로 벌어졌다. 핍별 fill을 한 Path로 합친 뒤에도
        //    같은 형태가 나오지 않는지, 마름모 아래-오른쪽 변에서 1.2pt 이상 떨어진
        //    어두운 픽셀을 직접 센다. 배율에는 실제 창 경로(보드 1.375 × 2x)를 넣는다.
        let four = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)
        let fourLayout = pipLayout(rank: .four, in: four)
        for device in [CGFloat(1), 1.375, 2, 2.75] {
            let renderer = ImageRenderer(content: CardFaceProbe(rank: .four, suit: .diamonds, scale: 1))
            renderer.scale = device
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "4♦ 카드 \(device)x 렌더")
                continue
            }
            let u = CGFloat(image.width) / Metrics.cardW
            let half = fourLayout.size / 2
            var stray = 0
            for center in fourLayout.centers where center.y < Metrics.cardH / 2 {
                let y0 = Int(((center.y + 2) * u).rounded())
                let y1 = Int(((center.y + half + 1) * u).rounded())
                for y in y0...max(y0, y1) where y >= 0 && y < px.h {
                    // 아래-오른쪽 변: x = cx + half - (y - cy). 변에서 1.2pt 밖만 본다.
                    let edge = center.x + half - (CGFloat(y) / u - center.y)
                    let x0 = max(0, Int(((edge + 1.2) * u).rounded()))
                    let x1 = min(px.w, Int(((center.x + half + 2) * u).rounded()))
                    guard x0 < x1 else { continue }
                    for x in x0..<x1 where px.data[y * px.w + x] < 100 {
                        stray += 1
                    }
                }
            }
            expect(stray == 0, "4♦ \(device)x 핍 아래-안쪽 잉크 없음", "잉여 픽셀 \(stray)개")
        }
    }

    /// 뒷면을 미리 구운 비트맵으로 그리는 경로를 확인한다.
    ///
    /// 실제 창에서 Canvas 벡터 뒷면의 타일 캐시가 앞면 카드 위로 늦게 합성되어
    /// 검은 마름모가 반복해서 나타났다. 이제 보드는 이미지 한 장만 그리고,
    /// 이미지는 테마·픽셀 크기별로 한 번만 굽는다.
    private static func checkCardBackBitmap() {
        let size = Metrics.cardSize
        for key in backKeys {
            guard let theme = backThemes[key] else {
                expect(false, "뒷면 테마 \(key)")
                continue
            }
            guard let image = CardBackImage.image(style: key, theme: theme, size: size,
                                                  displayScale: 2) else {
                expect(false, "\(key) 뒷면 비트맵")
                continue
            }
            expect(image.width == Int(size.width * 2) && image.height == Int(size.height * 2),
                   "\(key) 뒷면 비트맵 2x 크기", "\(image.width)x\(image.height)")
            let again = CardBackImage.image(style: key, theme: theme, size: size,
                                            displayScale: 2)
            expect(again === image, "\(key) 뒷면 비트맵 캐시 재사용")
            if let px = grayPixels(image) {
                let center = px.data[(px.h / 2) * px.w + px.w / 2]
                let corner = px.data[0]
                expect(center < 200, "\(key) 뒷면 가운데 채움", "밝기 \(center)")
                expect(corner > 240, "\(key) 뒷면 모서리 투명", "밝기 \(corner)")
            }
        }

        // 화면 배율이 다르면 다른 크기로 굽는다(2x 이미지를 3x에 늘려 쓰지 않는다).
        if let theme = backThemes["lattice"] {
            let two = CardBackImage.image(style: "lattice", theme: theme, size: size,
                                          displayScale: 2)
            let three = CardBackImage.image(style: "lattice", theme: theme, size: size,
                                            displayScale: 3)
            expect(two !== three, "화면 배율별 뒷면 비트맵 분리")
            expect(three?.width == Int(size.width * 3), "3x 뒷면 비트맵 크기",
                   "\(three?.width ?? 0)x\(three?.height ?? 0)")
        }

        // 실제 그리기 경로(`drawCardBack(image:)`)로 카드 크기에 그려 본다.
        if let theme = backThemes["lattice"],
           let image = CardBackImage.image(style: "lattice", theme: theme, size: size,
                                           displayScale: 2) {
            let renderer = ImageRenderer(content: BackBitmapProbe(image: image))
            renderer.scale = 2
            if let rendered = renderer.cgImage, let px = grayPixels(rendered) {
                let center = px.data[(px.h / 2) * px.w + px.w / 2]
                let corner = px.data[0]
                expect(center < 200, "뒷면 비트맵 그리기 가운데 채움", "밝기 \(center)")
                expect(corner > 240, "뒷면 비트맵 그리기 모서리 투명", "밝기 \(corner)")
            } else {
                expect(false, "뒷면 비트맵 그리기 렌더")
            }
        }
    }

    /// `drawCardBack(image:)` 경로만 그리는 표본.
    struct BackBitmapProbe: View {
        let image: CGImage

        var body: some View {
            Canvas { context, size in
                var ctx = context
                drawCardBack(&ctx, rect: CGRect(origin: .zero, size: size),
                             style: "lattice", theme: backThemes["lattice"]!, image: image)
            }
            .frame(width: Metrics.cardW, height: Metrics.cardH)
        }
    }

    /// 바깥과 이어지지 않은 흰 픽셀 하나의 좌표(진단용).
    private static func enclosedWhitePoint(_ px: (w: Int, h: Int, data: [UInt8])) -> (Int, Int)? {
        let w = px.w, h = px.h
        func light(_ x: Int, _ y: Int) -> Bool { px.data[y * w + x] > 200 }
        var seen = [Bool](repeating: false, count: w * h)
        var stack: [(Int, Int)] = []
        for x in 0..<w {
            for y in [0, h - 1] where light(x, y) && !seen[y * w + x] {
                seen[y * w + x] = true; stack.append((x, y))
            }
        }
        for y in 0..<h {
            for x in [0, w - 1] where light(x, y) && !seen[y * w + x] {
                seen[y * w + x] = true; stack.append((x, y))
            }
        }
        while let (cx, cy) = stack.popLast() {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = cx + dx, ny = cy + dy
                guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                let i = ny * w + nx
                if !seen[i] && light(nx, ny) { seen[i] = true; stack.append((nx, ny)) }
            }
        }
        for y in 0..<h {
            for x in 0..<w where light(x, y) && !seen[y * w + x] {
                return (x, y)
            }
        }
        return nil
    }

    /// 영역 안에서 바깥과 이어지지 않은 흰 픽셀(구멍)의 수.
    private static func enclosedWhite(_ px: (w: Int, h: Int, data: [UInt8]),
                                      x0: Int, y0: Int, x1: Int, y1: Int) -> Int {
        let w = px.w
        let width = max(0, x1 - x0), height = max(0, y1 - y0)
        guard width > 0, height > 0 else { return 0 }
        func light(_ x: Int, _ y: Int) -> Bool {
            guard x >= x0, x < x1, y >= y0, y < y1 else { return false }
            return px.data[y * w + x] > 200
        }
        var seen = [Bool](repeating: false, count: width * height)
        var stack: [(Int, Int)] = []
        for x in 0..<width {
            if light(x0 + x, y0) && !seen[x] { seen[x] = true; stack.append((x, 0)) }
            let last = (height - 1) * width + x
            if light(x0 + x, y1 - 1) && !seen[last] {
                seen[last] = true; stack.append((x, height - 1))
            }
        }
        for y in 0..<height {
            if light(x0, y0 + y) && !seen[y * width] {
                seen[y * width] = true; stack.append((0, y))
            }
            let last = y * width + width - 1
            if light(x1 - 1, y0 + y) && !seen[last] {
                seen[last] = true; stack.append((width - 1, y))
            }
        }
        while let (cx, cy) = stack.popLast() {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = cx + dx, ny = cy + dy
                guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                let index = ny * width + nx
                if !seen[index] && light(x0 + nx, y0 + ny) {
                    seen[index] = true
                    stack.append((nx, ny))
                }
            }
        }
        var holes = 0
        for y in 0..<height {
            for x in 0..<width where !seen[y * width + x] && light(x0 + x, y0 + y) {
                holes += 1
            }
        }
        return holes
    }

    private static func checkRender() {
        let controller = GameController()

        func render<V: View>(_ view: V, _ name: String,
                             minWidth: Int = 700, minHeight: Int = 600) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = renderer.cgImage
            expect(image != nil, "\(name) 렌더")
            if let image {
                expect(image.width >= minWidth && image.height >= minHeight,
                       "\(name) 렌더 크기", "\(image.width)×\(image.height)")
            }
        }

        for kind in GameKind.allCases {
            controller.newGame(kind: kind)
            render(RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH),
                   "\(kind.rawValue) 화면", minWidth: 1000, minHeight: 700)
        }

        controller.settings.language = .ko
        render(DailyView(controller: controller), "오늘의 도전 화면")
        render(StarClubView(controller: controller), "별 클럽 화면", minWidth: 760)
        render(CollectionsView(controller: controller), "컬렉션 화면", minWidth: 880)
        if let collection = CollectionCatalog.collection(id: "game.klondike") {
            render(CollectionDetailView(controller: controller,
                                        collection: collection,
                                        onBack: {}, onClose: {})
                    .frame(width: 920, height: 720),
                   "컬렉션 상세 화면", minWidth: 880)
        }

        controller.newGame(kind: .klondike)
        for (table, back) in [("wine", "chevron"), ("ocean", "stars"), ("plum", "waves")] {
            controller.settings.table = table
            controller.settings.back = back
            render(RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH),
                   "\(table) 테마 화면", minWidth: 1000, minHeight: 700)
        }
        controller.settings.table = "green"
        controller.settings.back = "lattice"
        controller.settings.language = .en
    }
}
