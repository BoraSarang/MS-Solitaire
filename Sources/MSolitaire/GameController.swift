// GameController.swift — 판 상태·입력·저장·통계·설정을 한곳에서 관리한다.

import SwiftUI
import MSolitaireKit

// MARK: - 모델

enum LanguageSetting: String, Codable, CaseIterable, Identifiable {
    case system
    case en
    case ko

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .system: return "lang.system"
        case .en: return "lang.en"
        case .ko: return "lang.ko"
        }
    }

    var code: String {
        switch self {
        case .en: return "en"
        case .ko: return "ko"
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("ko") ? "ko" : "en"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var table: String = "green"
    var back: String = "lattice"
    var language: LanguageSetting = .system
    var klondikeDraw: Int = 1
    var spiderSuits: Int = 1
    var soundEnabled: Bool = true
    /// 안전한 카드(에이스·2·더 필요 없는 카드)를 파운데이션으로 자동 이동.
    var autoMoveEnabled: Bool = true
    /// 파운데이션 이동만으로 이길 수 있으면 판을 자동으로 끝낸다.
    var autoFinishEnabled: Bool = true

    init() {}

    private enum CodingKeys: String, CodingKey {
        case table, back, language, klondikeDraw, spiderSuits, soundEnabled
        case autoMoveEnabled, autoFinishEnabled
    }

    /// v0.1.0 설정 파일에는 soundEnabled 키가 없다. 없으면 켜짐으로 읽는다.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        table = try container.decodeIfPresent(String.self, forKey: .table) ?? "green"
        back = try container.decodeIfPresent(String.self, forKey: .back) ?? "lattice"
        language = try container.decodeIfPresent(LanguageSetting.self, forKey: .language) ?? .system
        klondikeDraw = try container.decodeIfPresent(Int.self, forKey: .klondikeDraw) ?? 1
        spiderSuits = try container.decodeIfPresent(Int.self, forKey: .spiderSuits) ?? 1
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        autoMoveEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoMoveEnabled) ?? true
        autoFinishEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoFinishEnabled) ?? true
    }
}

struct GameStat: Codable, Equatable {
    var played: Int = 0
    var won: Int = 0
    var bestScore: Int = 0
    var bestTime: Int = 0

    var winRate: Double {
        played > 0 ? Double(won) / Double(played) : 0
    }

    /// 난이도별 요약처럼 여러 전적을 하나로 합칠 때 쓴다.
    mutating func merge(_ other: GameStat) {
        played += other.played
        won += other.won
        bestScore = max(bestScore, other.bestScore)
        if other.bestTime > 0, bestTime == 0 || other.bestTime < bestTime {
            bestTime = other.bestTime
        }
    }

    private enum CodingKeys: String, CodingKey {
        case played, won, bestScore, bestTime
    }

    init() {}

    /// v0.1.0 파일처럼 일부 키가 없어도 읽는다.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        played = try container.decodeIfPresent(Int.self, forKey: .played) ?? 0
        won = try container.decodeIfPresent(Int.self, forKey: .won) ?? 0
        bestScore = try container.decodeIfPresent(Int.self, forKey: .bestScore) ?? 0
        bestTime = try container.decodeIfPresent(Int.self, forKey: .bestTime) ?? 0
    }
}

/// 난이도·변형별 전적의 한 줄. 키는 stats.json에 그대로 남으므로 바꾸지 않는다.
struct StatVariant: Identifiable {
    let key: String
    let kind: GameKind
    let options: GameOptions
    let titleKey: String

    var id: String { key }
    var tier: Int { GameDifficulty.tier(for: kind, options: options) }
}

enum StatVariants {
    /// 실제로 둔 판의 옵션으로 키를 만든다. 설정을 바꿔도 지난 기록이 섞이지 않는다.
    static func key(kind: GameKind, options: GameOptions) -> String {
        switch kind {
        case .klondike:
            return "klondike.\(options.klondikeDraw == 3 ? 3 : 1)"
        case .spider:
            let suits = [1, 2, 4].contains(options.spiderSuits) ? options.spiderSuits : 1
            return "spider.\(suits)"
        case .freeCell, .pyramid, .triPeaks, .golf, .yukon:
            return kind.rawValue
        }
    }

    /// 화면에 보여 줄 변형 목록. 한 가지뿐인 게임은 게임 행과 같은 값을 쓴다.
    static func all(for kind: GameKind) -> [StatVariant] {
        switch kind {
        case .klondike:
            return [1, 3].map { draw in
                StatVariant(key: "klondike.\(draw)", kind: kind,
                            options: GameOptions(klondikeDraw: draw),
                            titleKey: "variant.klondike.\(draw)")
            }
        case .spider:
            return [1, 2, 4].map { suits in
                StatVariant(key: "spider.\(suits)", kind: kind,
                            options: GameOptions(spiderSuits: suits),
                            titleKey: "variant.spider.\(suits)")
            }
        case .freeCell, .pyramid, .triPeaks, .golf, .yukon:
            return [StatVariant(key: kind.rawValue, kind: kind,
                                options: .standard, titleKey: kind.titleKey)]
        }
    }
}

struct Stats: Codable, Equatable {
    /// 게임별 합계. 예전 파일과의 호환을 위해 그대로 둔다.
    var games: [String: GameStat] = [:]
    /// 난이도·변형별 기록. v0.7.5 이전 stats.json에는 없으므로 없으면 빈 사전.
    var variants: [String: GameStat] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case games, variants
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        games = try container.decodeIfPresent([String: GameStat].self, forKey: .games) ?? [:]
        variants = try container.decodeIfPresent([String: GameStat].self,
                                                 forKey: .variants) ?? [:]
    }

    func stat(_ kind: GameKind) -> GameStat {
        games[kind.rawValue] ?? GameStat()
    }

    func variantStat(_ kind: GameKind, options: GameOptions) -> GameStat {
        variants[StatVariants.key(kind: kind, options: options)] ?? GameStat()
    }

    func variantStat(_ variant: StatVariant) -> GameStat {
        variants[variant.key] ?? GameStat()
    }

    mutating func recordWin(_ kind: GameKind, options: GameOptions,
                            score: Int, time: Int) {
        var stat = games[kind.rawValue] ?? GameStat()
        stat.played += 1
        stat.won += 1
        stat.bestScore = max(stat.bestScore, score)
        if stat.bestTime == 0 || time < stat.bestTime {
            stat.bestTime = time
        }
        games[kind.rawValue] = stat

        let key = StatVariants.key(kind: kind, options: options)
        var variant = variants[key] ?? GameStat()
        variant.played += 1
        variant.won += 1
        variant.bestScore = max(variant.bestScore, score)
        if variant.bestTime == 0 || time < variant.bestTime {
            variant.bestTime = time
        }
        variants[key] = variant
    }

    mutating func recordLoss(_ kind: GameKind, options: GameOptions) {
        var stat = games[kind.rawValue] ?? GameStat()
        stat.played += 1
        games[kind.rawValue] = stat

        let key = StatVariants.key(kind: kind, options: options)
        var variant = variants[key] ?? GameStat()
        variant.played += 1
        variants[key] = variant
    }

    /// 난이도 요약에 쓰는 합계. 예전 기록은 변형을 알 수 없어 포함되지 않는다.
    var variantPlayed: Int {
        variants.values.reduce(0) { $0 + $1.played }
    }

    /// 변형을 알 수 없는 예전 기록 수.
    var legacyPlayed: Int {
        max(0, games.values.reduce(0) { $0 + $1.played } - variantPlayed)
    }

    /// 한 게임에서 변형을 알 수 없는 예전 기록(판·승). 없으면 nil.
    /// 최고 점수·최단 시간은 합계와 변형 기록을 안전하게 분리할 수 없어 비워 둔다.
    func legacyStat(_ kind: GameKind) -> GameStat? {
        let total = stat(kind)
        var known = GameStat()
        for variant in StatVariants.all(for: kind) {
            known.merge(variants[variant.key] ?? GameStat())
        }
        let played = max(0, total.played - known.played)
        guard played > 0 else { return nil }
        var legacy = GameStat()
        legacy.played = played
        legacy.won = max(0, total.won - known.won)
        return legacy
    }
}

struct SavedGame: Codable {
    var snapshot: GameSnapshot
    var elapsed: Int
    /// v0.3.0에서 추가. 기존 save.json에는 없으므로 nil로 읽힌다.
    var challenge: ActiveChallenge?
    var usedUndo: Bool?
    var usedHint: Bool?
}

struct Selection: Equatable {
    let pile: PileID
    let index: Int
}

// MARK: - 컨트롤러

@MainActor
final class GameController: ObservableObject {
    @Published private(set) var revision = 0
    @Published private(set) var kind: GameKind = .klondike
    @Published private(set) var game: BaseGame
    @Published var settings: AppSettings {
        didSet { settingsChanged(from: oldValue) }
    }
    @Published private(set) var stats: Stats
    @Published private(set) var dailyState: DailyState
    @Published private(set) var collectionState: CollectionState
    @Published private(set) var achievementState: AchievementState
    @Published private(set) var weeklyState: WeeklyState
    @Published private(set) var seasonState: SeasonState
    @Published private(set) var albumState: AlbumState
    @Published private(set) var puzzleState: PuzzleState
    @Published private(set) var climbState: ClimbState
    @Published private(set) var activeChallenge: ActiveChallenge?
    @Published private(set) var lastChallengeSummary: ChallengeSummary?
    /// 마지막 승리에서 앨범에 추가된 카드. 결과 패널에서 한 번 보여 준다.
    @Published private(set) var lastAlbumCard: AlbumCard?
    @Published var selection: Selection?
    @Published var hint: Hint?
    @Published var message: String?
    /// 1초마다 바뀌지만 @Published가 아니다. 상단 시간 타일만 TimelineView로 갱신해
    /// 매초 RootView 전체(카드 판 포함)를 다시 그리지 않는다.
    var elapsed: Int = 0
    @Published var showWin = false
    @Published var showLost = false
    @Published var showSettings = false
    @Published var showStats = false
    @Published var showDaily = false
    @Published var showStarClub = false
    @Published var showCollections = false
    @Published var showJourney = false
    @Published var journeyTab: JourneyTab = .weekly
    @Published var showHelp = false
    @Published var showNewConfirm = false
    @Published var showRestartConfirm = false
    @Published var achievementToastID: String?
    @Published private(set) var pendingNewKind: GameKind?
    /// 난이도 메뉴에서 고른 새 판의 옵션. 확인 전에는 적용하지 않는다.
    @Published private(set) var pendingOptions: GameOptions?
    /// 마지막으로 열었던 컬렉션. 컬렉션 시트를 다시 열면 이 상세로 바로 들어간다.
    @Published var collectionReturnID: String?

    /// 첫 이동 전에는 시간이 흐르지 않는다. 배분한 화면을 보는 시간은 기록에 넣지 않는다.
    /// 이동을 한 번이라도 하면 켜지고, 실행 취소로 되돌려도 켜진 채로 둔다(실제 경과 시간).
    private(set) var hasStartedClock = false

    private var undoStack: [GameSnapshot] = []
    /// 패배 직전 국면. 결과 패널에서 되살릴 때 등반 실행 취소 예산과 무관하게 쓴다.
    private var lossRecovery: GameSnapshot?
    private var timer: Timer?
    private var outcomeRecorded = false
    /// 패배는 결과 패널을 닫거나 새 판을 시작할 때 확정한다. 그 전에는 실행 취소로 되돌릴 수 있다.
    private var pendingLoss = false
    private var usedUndoThisGame = false
    private var usedHintThisGame = false
    private var suppressSettingsNote = false
    private var treasureCacheKey: String?
    private var treasureCache: TreasureHunt?
    private var messageToken = UUID()
    private var hintToken = UUID()
    private var achievementToastToken = UUID()

    /// 자체 검사·스냅숏 도구가 실제 사용자 데이터와 분리할 때 쓴다.
    /// 정적 URL이 먼저 초기화돼도 이후 접근마다 다시 반영되도록 computed로 둔다.
    static var dataDirectoryOverride: URL?

    private static var supportURL: URL {
        let base: URL
        if let override = dataDirectoryOverride {
            base = override
        } else if let override = getenv("MS_SOLITAIRE_DATA_DIR"), override.pointee != 0 {
            base = URL(fileURLWithPath: String(cString: override), isDirectory: true)
        } else {
            base = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/MS-Solitaire", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private static var settingsURL: URL { supportURL.appendingPathComponent("settings.json") }
    private static var statsURL: URL { supportURL.appendingPathComponent("stats.json") }
    private static var saveURL: URL { supportURL.appendingPathComponent("save.json") }
    private static var dailyURL: URL { supportURL.appendingPathComponent("daily.json") }
    private static var achievementsURL: URL { supportURL.appendingPathComponent("achievements.json") }
    private static var collectionsURL: URL { supportURL.appendingPathComponent("collections.json") }
    private static var weeklyURL: URL { supportURL.appendingPathComponent("weekly.json") }
    private static var seasonURL: URL { supportURL.appendingPathComponent("season.json") }
    private static var albumURL: URL { supportURL.appendingPathComponent("album.json") }
    private static var puzzlesURL: URL { supportURL.appendingPathComponent("puzzles.json") }
    private static var climbURL: URL { supportURL.appendingPathComponent("climb.json") }
    private static var logURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/MS-Solitaire.log")
    }

    // MARK: 초기화

    init() {
        let loadedSettings = Self.load(AppSettings.self, from: Self.settingsURL) ?? AppSettings()
        let loadedStats = Self.load(Stats.self, from: Self.statsURL) ?? Stats()
        let loadedDaily = Self.load(DailyState.self, from: Self.dailyURL) ?? DailyState()
        let loadedCollections = Self.load(CollectionState.self, from: Self.collectionsURL)
            ?? CollectionState()
        let loadedAchievements = Self.load(AchievementState.self, from: Self.achievementsURL)
            ?? AchievementState()
        let loadedWeekly = Self.load(WeeklyState.self, from: Self.weeklyURL)
            ?? WeeklyState()
        let loadedSeason = Self.load(SeasonState.self, from: Self.seasonURL)
            ?? SeasonState()
        let loadedAlbum = Self.load(AlbumState.self, from: Self.albumURL)
            ?? AlbumState()
        let loadedPuzzles = Self.load(PuzzleState.self, from: Self.puzzlesURL)
            ?? PuzzleState()
        let loadedClimb = Self.load(ClimbState.self, from: Self.climbURL)
            ?? ClimbState.empty

        var startKind: GameKind = .klondike
        var startGame: BaseGame
        var startElapsed = 0
        var startChallenge: ActiveChallenge?
        var startUsedUndo = false
        var startUsedHint = false
        var restored = false
        var redealt = false

        if let saved = Self.load(SavedGame.self, from: Self.saveURL),
           saved.snapshot.status == .playing {
            startKind = saved.snapshot.kind
            let options = saved.snapshot.options
            let savedChallenge = saved.challenge.flatMap { active -> ActiveChallenge? in
                guard active.gameKind == startKind else { return nil }
                if active.mode == .collection,
                   CollectionCatalog.challenge(id: active.id) == nil {
                    return nil
                }
                return active
            }
            // 감사에서 시드가 바뀐 도전을 그대로 복원하면 풀 수 없는 판이 다시 나온다.
            // 아직 둔 수가 없을 때만 새 시드로 다시 배분하고, 진행한 판은 그대로 둔다.
            if saved.snapshot.moves == 0, let active = savedChallenge,
               let seed = Self.currentSeed(for: active), seed != saved.snapshot.seed {
                startGame = GameFactory.make(kind: startKind, seed: seed, options: options)
                startChallenge = active
                redealt = true
            } else {
                startGame = GameFactory.make(kind: startKind,
                                             seed: saved.snapshot.seed,
                                             options: options)
                startGame.restore(saved.snapshot)
                startElapsed = max(0, saved.elapsed)
                startChallenge = savedChallenge
                startUsedUndo = saved.usedUndo ?? false
                startUsedHint = saved.usedHint ?? false
                restored = true
            }
        } else {
            let options = GameOptions(klondikeDraw: loadedSettings.klondikeDraw,
                                      spiderSuits: loadedSettings.spiderSuits)
            startGame = GameFactory.make(kind: startKind, seed: GameFactory.randomSeed(), options: options)
        }

        if !loadedStats.games.isEmpty {
            // 통계 파일이 손상되지 않았는지 확인하는 김에 다시 저장한다.
            Self.write(loadedStats, to: Self.statsURL)
        }

        self.settings = loadedSettings
        self.stats = loadedStats
        self.dailyState = loadedDaily
        self.collectionState = loadedCollections
        self.achievementState = loadedAchievements
        self.weeklyState = loadedWeekly
        self.seasonState = loadedSeason
        self.albumState = loadedAlbum
        self.puzzleState = loadedPuzzles
        self.climbState = loadedClimb
        self.kind = startKind
        self.game = startGame
        self.elapsed = startElapsed
        self.hasStartedClock = startElapsed > 0 || startGame.moves > 0
        self.activeChallenge = startChallenge
        self.collectionReturnID = startChallenge.flatMap {
            $0.mode == .collection ? CollectionCatalog.challenge(id: $0.id)?.collection.id : nil
        }
        self.usedUndoThisGame = startUsedUndo
        self.usedHintThisGame = startUsedHint

        L10n.shared.set(code: loadedSettings.language.code)
        SoundPlayer.shared.isEnabled = loadedSettings.soundEnabled
        if restored { showMessage(L("msg.restored")) }
        if redealt { showMessage(L("msg.restored.redealt")) }
        startTimer()
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: 저장

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            log("decode \(url.lastPathComponent) failed: \(error)")
            return nil
        }
    }

    private static func write<T: Encodable>(_ value: T, to url: URL) {
        do {
            let data = try JSONEncoder().encode(value)
            try data.write(to: url, options: [.atomic])
        } catch {
            log("write \(url.lastPathComponent) failed: \(error)")
        }
    }

    private static func log(_ text: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(text)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? FileManager.default.createDirectory(
                at: logURL.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try? data.write(to: logURL, options: [.atomic])
        }
    }

    func saveNow() {
        save()
    }

    private func save() {
        if game.status == .playing {
            Self.write(SavedGame(snapshot: game.snapshot(),
                                 elapsed: elapsed,
                                 challenge: activeChallenge,
                                 usedUndo: usedUndoThisGame,
                                 usedHint: usedHintThisGame),
                       to: Self.saveURL)
        } else {
            try? FileManager.default.removeItem(at: Self.saveURL)
        }
        Self.write(settings, to: Self.settingsURL)
        Self.write(stats, to: Self.statsURL)
    }

    private func saveChallenges() {
        Self.write(dailyState, to: Self.dailyURL)
        Self.write(collectionState, to: Self.collectionsURL)
        Self.write(achievementState, to: Self.achievementsURL)
        Self.write(weeklyState, to: Self.weeklyURL)
        Self.write(seasonState, to: Self.seasonURL)
        Self.write(albumState, to: Self.albumURL)
        Self.write(puzzleState, to: Self.puzzlesURL)
        Self.write(climbState, to: Self.climbURL)
    }

    private func settingsChanged(from old: AppSettings) {
        L10n.shared.set(code: settings.language.code)
        SoundPlayer.shared.isEnabled = settings.soundEnabled
        if settings.soundEnabled && !old.soundEnabled {
            SoundPlayer.shared.play(.select)
        }
        if !suppressSettingsNote,
           settings.klondikeDraw != old.klondikeDraw || settings.spiderSuits != old.spiderSuits {
            showMessage(L("settings.note"))
        }
        Self.write(settings, to: Self.settingsURL)
        bump()
    }

    // MARK: 새 게임·전환

    func newGame(kind newKind: GameKind? = nil, options requested: GameOptions? = nil) {
        commitPendingLoss()
        if isClimbing { pauseClimb() }
        let hadChallenge = activeChallenge != nil
        let abandoned = abandonActiveChallenge()
        let target = newKind ?? kind
        kind = target
        if let requested {
            applyDifficulty(kind: target, options: requested)
        }
        let options = requested ?? GameOptions(klondikeDraw: settings.klondikeDraw,
                                               spiderSuits: settings.spiderSuits)
        game = GameFactory.make(kind: target, seed: GameFactory.randomSeed(), options: options)
        gameDay = today
        pendingOptions = nil
        clearActionState()
        elapsed = 0
        startTimer()
        if abandoned {
            showMessage(L("msg.challenge.abandoned"))
        } else if hadChallenge {
            showMessage(L("msg.collection.left"))
        } else {
            showMessage(L("msg.new.deal"))
        }
        SoundPlayer.shared.play(.deal)
        save()
        bump()
    }

    /// 난이도 메뉴에서 고른 값만 설정에 반영한다. 다른 게임의 설정은 건드리지 않는다.
    private func applyDifficulty(kind: GameKind, options: GameOptions) {
        suppressSettingsNote = true
        switch kind {
        case .klondike:
            settings.klondikeDraw = options.klondikeDraw
        case .spider:
            settings.spiderSuits = options.spiderSuits
        case .freeCell, .pyramid, .triPeaks, .golf, .yukon:
            break
        }
        suppressSettingsNote = false
    }

    private func clearActionState() {
        selection = nil
        hint = nil
        message = nil
        undoStack.removeAll()
        lossRecovery = nil
        hasStartedClock = false
        outcomeRecorded = false
        pendingLoss = false
        usedUndoThisGame = false
        usedHintThisGame = false
        lastChallengeSummary = nil
        lastAlbumCard = nil
        showWin = false
        showLost = false
    }

    func requestNewGame(kind newKind: GameKind? = nil, options: GameOptions? = nil) {
        let target = newKind ?? kind
        // 지금 판과 같은 난이도를 다시 고르면 새 판을 만들지 않는다.
        if let options, target == kind, isSameVariant(options) {
            showMessage(L("msg.difficulty.same"))
            return
        }
        // 도전 중에는 진행이 없어도 난이도를 바꾸면 기권되므로 확인을 받는다.
        if hasProgress || (options != nil && activeChallenge != nil) {
            pendingNewKind = target
            pendingOptions = options
            showNewConfirm = true
        } else {
            newGame(kind: target, options: options)
        }
    }

    /// 선택한 옵션이 지금 판의 난이도와 같은지. 게임별로 쓰는 값만 비교한다.
    func isSameVariant(_ options: GameOptions) -> Bool {
        switch kind {
        case .klondike:
            return options.klondikeDraw == game.options.klondikeDraw
        case .spider:
            return options.spiderSuits == game.options.spiderSuits
        case .freeCell, .pyramid, .triPeaks, .golf, .yukon:
            return true
        }
    }

    /// 현재 게임에서 고를 수 있는 난이도. 한 가지뿐인 게임은 메뉴를 만들지 않는다.
    var difficultyVariants: [StatVariant] {
        StatVariants.all(for: kind)
    }

    /// 지금 판의 난이도(변형) 키.
    var currentVariantKey: String {
        StatVariants.key(kind: kind, options: game.options)
    }

    func isCurrentVariant(_ variant: StatVariant) -> Bool {
        variant.kind == kind && variant.key == currentVariantKey
    }

    func confirmPendingNewGame() {
        let target = pendingNewKind
        let options = pendingOptions
        pendingNewKind = nil
        pendingOptions = nil
        showNewConfirm = false
        newGame(kind: target, options: options)
    }

    func cancelPendingNewGame() {
        pendingNewKind = nil
        pendingOptions = nil
        showNewConfirm = false
    }

    func resetProgress() {
        stats = Stats()
        dailyState = DailyState()
        collectionState = CollectionState()
        achievementState = AchievementState()
        weeklyState = WeeklyState()
        seasonState = SeasonState()
        albumState = AlbumState()
        puzzleState = PuzzleState()
        climbState = ClimbState()
        activeChallenge = nil
        lastChallengeSummary = nil
        lastAlbumCard = nil
        pendingLoss = false
        gameDay = today
        usedUndoThisGame = false
        usedHintThisGame = false
        Self.write(stats, to: Self.statsURL)
        saveChallenges()
        save()
        showMessage(L("msg.progress.reset"))
        bump()
    }

    /// v0.2.0 호출부 호환.
    func resetStats() {
        resetProgress()
    }

    /// 지금 카탈로그가 쓰는 도전 시드. 감사로 시드가 바뀐 저장 판을 구분한다.
    private static func currentSeed(for challenge: ActiveChallenge) -> UInt64? {
        switch challenge.mode {
        case .collection:
            return CollectionCatalog.challenge(id: challenge.id)?.challenge.seed
        case .weekly:
            guard let parsed = WeeklyPlan.parseStageID(challenge.id) else { return nil }
            let stages = WeeklyPlan.make(weekStart: parsed.weekStart).stages
            guard stages.indices.contains(parsed.stage) else { return nil }
            return stages[parsed.stage].seed
        case .puzzle:
            return PuzzleCatalog.puzzle(id: challenge.id)?.seed
        case .daily, .event, .climb:
            return nil
        }
    }

    /// 자체 검사·스냅숏 복원용. 통계·일일·컬렉션·배지·여정 상태를 한 번에 교체한다.
    func restoreProgress(stats: Stats, daily: DailyState,
                         collections: CollectionState = CollectionState(),
                         achievements: AchievementState,
                         weekly: WeeklyState = WeeklyState(),
                         season: SeasonState = SeasonState(),
                         album: AlbumState = AlbumState(),
                         puzzles: PuzzleState = PuzzleState(),
                         climb: ClimbState = ClimbState()) {
        self.stats = stats
        self.dailyState = daily
        self.collectionState = collections
        self.achievementState = achievements
        self.weeklyState = weekly
        self.seasonState = season
        self.albumState = album
        self.puzzleState = puzzles
        self.climbState = climb
        Self.write(stats, to: Self.statsURL)
        saveChallenges()
        bump()
    }

    func restartDeal() {
        showRestartConfirm = false
        commitPendingLoss()
        if isClimbing {
            resetClimbStageBudget()
            startClimbStage()
            showMessage(L("msg.restart"))
            return
        }
        if let active = activeChallenge {
            _ = abandonActiveChallenge()
            switch active.mode {
            case .daily:
                startDaily(kind: active.gameKind, day: active.id, practice: true)
            case .event:
                startEvent(day: active.id, practice: true)
            case .collection:
                startCollectionChallenge(id: active.id, autoRestart: true)
            case .weekly:
                startWeeklyStage()
            case .puzzle:
                startPuzzle(id: active.id)
            case .climb:
                resetClimbStageBudget()
                startClimbStage()
            }
            return
        }

        let options = game.options
        let seed = game.seed
        game = GameFactory.make(kind: kind, seed: seed, options: options)
        clearActionState()
        elapsed = 0
        startTimer()
        showMessage(L("msg.restart"))
        SoundPlayer.shared.play(.deal)
        save()
        bump()
    }

    /// 진행 중인 판을 처음부터 다시 시작한다. 진행이 있으면 먼저 확인한다.
    func requestRestart() {
        if hasProgress {
            showRestartConfirm = true
        } else {
            restartDeal()
        }
    }

    func confirmRestart() {
        restartDeal()
    }

    func cancelRestart() {
        showRestartConfirm = false
    }

    /// 결과 패널에서 도전 목록으로 돌아간다. 컬렉션·주간·퍼즐은 해당 화면으로 연다.
    func returnToChallengeList() {
        guard let summary = lastChallengeSummary else { return }
        commitPendingLoss()
        showWin = false
        showLost = false
        switch summary.mode {
        case .collection:
            showCollections = true
        case .daily, .event:
            dailyReturnDay = summary.id
            showDaily = true
        case .weekly:
            journeyTab = .weekly
            showJourney = true
        case .puzzle:
            journeyTab = .puzzles
            showJourney = true
        case .climb:
            journeyTab = .climb
            showJourney = true
        }
    }

    var hasProgress: Bool {
        game.started && game.status == .playing && game.moves > 0
    }

    // MARK: 오늘의 도전·이벤트

    var today: String { DailyClock.todayKey() }

    /// 지금 판의 날짜. 자유 플레이는 오늘, 일일 도전은 그 도전의 날짜.
    /// 도전이 끝나 결과 패널이 떠 있는 동안에도 그 판의 보물을 그대로 보여 준다.
    private(set) var gameDay: String = DailyClock.todayKey()

    /// 결과 패널에서 오늘의 도전으로 돌아올 때 다시 열 날짜(일일·이벤트).
    var dailyReturnDay: String?

    /// 진행 중인 일일·이벤트 도전의 날짜. 도전 중에 목록을 다시 열면 이 날짜로 돌아간다.
    var activeDailyDay: String? {
        guard let active = activeChallenge,
              active.mode == .daily || active.mode == .event else { return nil }
        return active.id
    }

    /// 오늘의 도전 화면을 열 때 보여 줄 날짜.
    /// 명시한 날짜 → 결과 패널 복귀 날짜 → 진행 중인 도전 날짜 → 오늘 순서.
    func dailyLandingDay(requested: String? = nil) -> String {
        requested ?? dailyReturnDay ?? activeDailyDay ?? today
    }

    /// 날짜 선택 범위의 시작 — 두 달 전 1일.
    var dailyWindowStart: String {
        DailyClock.addMonths(DailyClock.startOfMonth(today), by: -2)
    }

    /// 오늘까지, 그리고 두 달 전 1일부터만 플레이할 수 있다.
    func canPlayDaily(day: String) -> Bool {
        day >= dailyWindowStart && day <= today
    }

    func dailyStars(on day: String) -> Int {
        dailyState.dailyStars(on: day)
    }

    func dailySummary(on day: String) -> DailyDaySummary {
        dailyState.summary(on: day)
    }

    func dailyChallenge(kind: GameKind, day: String? = nil) -> DailyChallenge {
        DailyChallenge.make(day: day ?? today, kind: kind)
    }

    func currentEvent(day: String? = nil) -> DailyEvent {
        DailyEvent.make(day: day ?? today)
    }

    func isActiveDaily(kind: GameKind, day: String? = nil) -> Bool {
        guard let active = activeChallenge else { return false }
        return active.mode == .daily
            && active.id == (day ?? today)
            && active.gameKind == kind
    }

    func isActiveEvent(day: String? = nil) -> Bool {
        guard let active = activeChallenge else { return false }
        return active.mode == .event && active.id == (day ?? today)
    }

    func startDaily(kind newKind: GameKind, day requestedDay: String? = nil,
                    practice: Bool = false) {
        let day = requestedDay ?? today
        guard canPlayDaily(day: day) else {
            showMessage(L("msg.daily.range"))
            return
        }
        let challenge = DailyChallenge.make(day: day, kind: newKind)
        if isActiveDaily(kind: newKind, day: day) {
            showMessage(L("msg.challenge.inprogress"))
            showDaily = false
            return
        }

        let isPast = day < today
        let abandoned = abandonActiveChallenge()
        var isPractice = practice
        let recorded = dailyState.dailyResult(day: day, kind: newKind) != nil
        if !isPractice && recorded { isPractice = true }

        applyChallenge(mode: .daily, id: day, kind: newKind,
                       seed: challenge.seed, options: challenge.options,
                       ranked: !isPractice)
        if recorded && !practice {
            showMessage(L(isPast ? "msg.daily.already.past" : "msg.daily.already"))
        } else if abandoned {
            showMessage(L("msg.challenge.abandoned"))
        } else if isPractice {
            showMessage(L("msg.daily.practice"))
        } else {
            showMessage(L(isPast ? "msg.daily.started.past" : "msg.daily.started"))
        }
        showDaily = false
        SoundPlayer.shared.play(.deal)
    }

    func startEvent(day requestedDay: String? = nil, practice: Bool = false) {
        let day = requestedDay ?? today
        guard canPlayDaily(day: day) else {
            showMessage(L("msg.daily.range"))
            return
        }
        let event = DailyEvent.make(day: day)
        if isActiveEvent(day: day) {
            showMessage(L("msg.challenge.inprogress"))
            showDaily = false
            return
        }

        let isPast = day < today
        let abandoned = abandonActiveChallenge()
        var isPractice = practice
        let recorded = dailyState.eventResult(day: day) != nil
        if !isPractice && recorded { isPractice = true }

        applyChallenge(mode: .event, id: day, kind: event.kind,
                       seed: event.seed, options: event.options,
                       ranked: !isPractice)
        if recorded && !practice {
            showMessage(L(isPast ? "msg.event.already.past" : "msg.event.already"))
        } else if abandoned {
            showMessage(L("msg.challenge.abandoned"))
        } else if isPractice {
            showMessage(L("msg.event.practice"))
        } else {
            showMessage(L(isPast ? "msg.event.started.past" : "msg.event.started"))
        }
        showDaily = false
        SoundPlayer.shared.play(.deal)
    }

    // MARK: 컬렉션

    func collectionDef(id: String) -> CollectionDef? {
        CollectionCatalog.collection(id: id)
    }

    func collectionProgress(id: String) -> CollectionProgress? {
        guard let def = CollectionCatalog.collection(id: id) else { return nil }
        return collectionState.progress(for: def)
    }

    func collectionResult(challengeID: String) -> DailyResult? {
        collectionState.result(challengeID: challengeID)
    }

    func isCollectionUnlocked(id: String) -> Bool {
        guard let def = CollectionCatalog.collection(id: id) else { return false }
        return starLevel >= def.unlockLevel
    }

    func isActiveCollection(challengeID: String) -> Bool {
        guard let active = activeChallenge else { return false }
        return active.mode == .collection && active.id == challengeID
    }

    func startCollectionChallenge(id: String, autoRestart: Bool = false) {
        guard let entry = CollectionCatalog.challenge(id: id) else { return }
        let collection = entry.collection
        let challenge = entry.challenge
        if !autoRestart && !isCollectionUnlocked(id: collection.id) {
            showMessage(LF("msg.collection.locked", collection.unlockLevel))
            return
        }
        if isActiveCollection(challengeID: id) {
            showMessage(L("msg.challenge.inprogress"))
            showCollections = false
            return
        }

        _ = abandonActiveChallenge()
        collectionReturnID = collection.id
        applyChallenge(mode: .collection, id: challenge.id, kind: challenge.kind,
                       seed: challenge.seed, options: challenge.options, ranked: true)
        showMessage(autoRestart ? L("msg.collection.restarted")
                                : L("msg.collection.started"))
        showCollections = false
        SoundPlayer.shared.play(.deal)
    }

    // MARK: 무한 등반

    var climbRun: ClimbRun? { climbState.run }

    /// 지금 화면이 등반 단계인지. 일시정지·런 종료면 false.
    var isClimbing: Bool {
        guard let run = climbState.run else { return false }
        return run.active && !run.paused
    }

    /// 새 런을 시작한다. 진행 중인 도전은 기권 처리한다.
    func startClimb(daily: Bool) {
        commitPendingLoss()
        _ = abandonActiveChallenge()
        let seed = daily ? ClimbPlan.dailySeed(day: today) : GameFactory.randomSeed()
        climbState.run = ClimbRun.make(seed: seed, daily: daily ? today : nil)
        climbState.pendingOffer = []
        climbState.lastSummary = nil
        showJourney = false
        startClimbStage()
        showMessage(L(daily ? "msg.climb.daily" : "msg.climb.started"))
    }

    /// 일시정지한 런을 이어서 연다. 유물 선택 대기면 단계는 시작하지 않는다.
    func resumeClimb() {
        guard var run = climbState.run, run.active else { return }
        run.paused = false
        climbState.run = run
        saveChallenges()
        guard !climbState.isChoosingRelic else {
            showJourney = true
            journeyTab = .climb
            return
        }
        showJourney = false
        startClimbStage()
    }

    /// 다른 게임을 하러 갈 때 런을 보존한다.
    func pauseClimb() {
        guard var run = climbState.run, run.active, !run.paused else { return }
        run.paused = true
        climbState.run = run
        saveChallenges()
        bump()
    }

    /// 런을 포기한다. 기록에는 남기지 않고 다음 런은 새 시드로 시작한다.
    func abandonClimb() {
        guard climbState.run != nil else { return }
        climbState.run = nil
        climbState.pendingOffer = []
        showWin = false
        showLost = false
        saveChallenges()
        bump()
    }

    /// 승리 후 고른 유물을 적용하고 다음 단계를 연다.
    func chooseClimbRelic(_ relic: ClimbRelic) {
        guard climbState.pendingOffer.contains(relic),
              var run = climbState.run, run.active else { return }
        run.takeRelic(relic)
        climbState.run = run
        climbState.pendingOffer = []
        showWin = false
        showLost = false
        startClimbStage()
        showMessage(L("msg.climb.relic"))
    }

    /// 결과 패널을 닫으며 유물을 고르지 않고 다음 단계로 넘어간다.
    func skipClimbRelic() {
        guard climbState.isChoosingRelic else { return }
        climbState.pendingOffer = []
        showWin = false
        showLost = false
        startClimbStage()
    }

    /// 현재 단계를 (다시) 배분한다. 예산은 저장된 값을 그대로 쓴다.
    private func startClimbStage() {
        guard let run = climbState.run, run.active else { return }
        commitPendingLoss()
        kind = run.kind
        game = GameFactory.make(kind: run.kind, seed: run.seed, options: run.options)
        gameDay = today
        activeChallenge = nil
        clearActionState()
        elapsed = 0
        startTimer()
        save()
        bump()
    }

    /// 수동 다시 시작은 같은 시드로 예산만 되돌린다.
    private func resetClimbStageBudget() {
        guard var run = climbState.run else { return }
        run.stageUndo = run.undoBudget
        run.stageHint = run.hintBudget
        run.usedUndo = false
        climbState.run = run
        saveChallenges()
    }

    private func spendClimbHint() {
        guard var run = climbState.run, run.active else { return }
        run.spendHint()
        climbState.run = run
        saveChallenges()
    }

    private func spendClimbUndo() {
        guard var run = climbState.run, run.active else { return }
        run.spendUndo()
        climbState.run = run
        saveChallenges()
    }

    /// 승리: 점수·승수·랩을 반영하고 유물 3개를 제안한다.
    private func finishClimbStageWin() {
        guard var run = climbState.run, run.active else { return }
        let before = climbState.record
        run.applyWin(base: game.score, seconds: elapsed)
        climbState.run = run
        let offerSeed = ClimbPlan.seed(runSeed: run.runSeed, lap: run.lap,
                                       stage: run.stage, attempt: run.attempt)
        climbState.pendingOffer = ClimbPlan.relicOffer(seed: offerSeed)
        lastChallengeSummary = climbChallengeSummary(run: run, outcome: .won,
                                                     score: run.score,
                                                     elapsed: elapsed,
                                                     record: before)
        saveChallenges()
    }

    /// 패배를 런에 반영한다. 런이 끝났으면 true.
    private func applyClimbLoss() -> Bool {
        guard var run = climbState.run, run.active else { return false }
        run.applyLoss()
        if run.active {
            climbState.run = run
            saveChallenges()
            return false
        }
        let before = climbState.record
        var record = climbState.record
        record.absorb(run)
        climbState.record = record
        climbState.lastSummary = ClimbSummary(
            score: run.score, lap: run.lap, wins: run.wins, daily: run.daily,
            newBestScore: run.score > before.bestScore,
            newBestLap: run.lap > before.bestLap,
            newBestWins: run.wins > before.bestWins)
        climbState.run = nil
        climbState.pendingOffer = []
        saveChallenges()
        return true
    }

    private func climbChallengeSummary(run: ClimbRun, outcome: DailyOutcome,
                                       score: Int, elapsed: Int = 0,
                                       record: ClimbRecord = ClimbRecord()) -> ChallengeSummary {
        let result = DailyResult(outcome: outcome, score: score, time: elapsed,
                                 moves: game.moves,
                                 met: outcome == .won ? [true] : [false])
        return ChallengeSummary(mode: .climb,
                                id: "lap-\(run.lap)-stage-\(run.stage + 1)",
                                kind: run.kind,
                                title: L("climb.title"),
                                labelKey: run.daily == nil ? "climb.free" : "climb.daily",
                                goals: [.win],
                                result: result,
                                ranked: false,
                                climbSummary: ClimbSummary(
                                    score: score, lap: run.lap, wins: run.wins,
                                    daily: run.daily,
                                    newBestScore: score > record.bestScore,
                                    newBestLap: run.lap > record.bestLap,
                                    newBestWins: run.wins > record.bestWins),
                                climbOffer: climbState.pendingOffer)
    }

    /// 런 종료 후 저장된 요약으로 결과 패널용 요약을 만든다.
    private func climbSummaryFromRecord() -> ChallengeSummary? {
        guard let stored = climbState.lastSummary else { return nil }
        let result = DailyResult(outcome: .lost, score: stored.score,
                                 time: elapsed, moves: game.moves, met: [false])
        return ChallengeSummary(mode: .climb, id: "run-end", kind: kind,
                                title: L("climb.title"),
                                labelKey: stored.daily == nil ? "climb.free" : "climb.daily",
                                goals: [.win], result: result, ranked: false,
                                climbSummary: stored)
    }

    private func applyChallenge(mode: ChallengeMode, id: String, kind newKind: GameKind,
                                seed: UInt64, options: GameOptions, ranked: Bool) {
        commitPendingLoss()
        if isClimbing { pauseClimb() }
        kind = newKind
        game = GameFactory.make(kind: newKind, seed: seed, options: options)
        gameDay = mode == .daily ? id : today
        clearActionState()
        activeChallenge = ActiveChallenge(mode: mode, id: id,
                                          gameKind: newKind, ranked: ranked)
        elapsed = 0
        startTimer()
        save()
        bump()
    }

    /// 진행 중인 도전을 기권 처리한다. 실제로 기록했으면 true.
    @discardableResult
    private func abandonActiveChallenge() -> Bool {
        guard let active = activeChallenge else { return false }
        activeChallenge = nil
        // 컬렉션·주간·퍼즐은 나가도 기권을 기록하지 않는다(재도전 자유).
        if active.mode == .collection || active.mode == .weekly || active.mode == .puzzle {
            return false
        }
        guard active.ranked else { return false }
        let result = DailyResult.abandoned(score: game.score, time: elapsed,
                                           moves: game.moves)
        storeChallengeResult(active: active, result: result)
        return true
    }

    private func storeChallengeResult(active: ActiveChallenge, result: DailyResult) {
        switch active.mode {
        case .daily:
            dailyState.recordDaily(day: active.id, kind: active.gameKind, result: result)
        case .event:
            dailyState.recordEvent(day: active.id, result: result)
        case .collection:
            collectionState.record(challengeID: active.id, result: result)
        case .weekly:
            guard let parsed = WeeklyPlan.parseStageID(active.id) else { return }
            weeklyState.record(weekStart: parsed.weekStart, stage: parsed.stage,
                               result: result)
        case .puzzle:
            puzzleState.record(puzzleID: active.id, result: result)
        case .climb:
            break
        }
        saveChallenges()
    }

    /// 상단 '지금 하는 모험' 칩. 진행 중인 도전이 없어도 살아 있는 등반 런은 보여 준다.
    var activePlayInfo: ActivePlayInfo? {
        if let active = activeChallenge, game.status == .playing {
            switch active.mode {
            case .daily:
                return ActivePlayInfo(mode: .daily, title: L("daily.title"),
                                      chipTitle: L("play.now.daily"), paused: false)
            case .event:
                let title = L(DailyEvent.make(day: active.id).titleKey)
                return ActivePlayInfo(mode: .event, title: title,
                                      chipTitle: L("play.now.event"), paused: false)
            case .collection:
                let title = CollectionCatalog.challenge(id: active.id)
                    .map { collectionTitle($0.collection, $0.challenge) }
                    ?? L("collection.attempt")
                return ActivePlayInfo(mode: .collection, title: title,
                                      chipTitle: L("play.now.collection"), paused: false)
            case .weekly:
                guard let parsed = WeeklyPlan.parseStageID(active.id) else {
                    return ActivePlayInfo(mode: .weekly, title: L("weekly.attempt"),
                                          chipTitle: L("weekly.attempt"), paused: false)
                }
                let plan = WeeklyPlan.make(weekStart: parsed.weekStart)
                guard parsed.stage < plan.stages.count else {
                    return ActivePlayInfo(mode: .weekly, title: L("weekly.attempt"),
                                          chipTitle: L("weekly.attempt"), paused: false)
                }
                return ActivePlayInfo(mode: .weekly,
                                      title: weeklyStageTitle(plan.stages[parsed.stage]),
                                      chipTitle: LF("play.now.weekly", parsed.stage + 1),
                                      paused: false)
            case .puzzle:
                let title = PuzzleCatalog.puzzle(id: active.id)?.name ?? L("puzzle.attempt")
                return ActivePlayInfo(mode: .puzzle, title: title,
                                      chipTitle: L("play.now.puzzle"), paused: false)
            case .climb:
                break
            }
        }
        guard let run = climbState.run, run.active else { return nil }
        return ActivePlayInfo(mode: .climb,
                              title: LF("climb.stage.title", run.wins + 1),
                              chipTitle: LF("play.now.climb", run.wins + 1),
                              paused: run.paused)
    }

    var activeChallengeInfo: ActiveChallengeInfo? {
        if activeChallenge == nil, let run = climbState.run, run.active,
           !run.paused, game.status == .playing {
            return ActiveChallengeInfo(mode: .climb,
                                       title: LF("climb.stage.title", run.wins + 1),
                                       labelKey: run.daily == nil ? "climb.free" : "climb.daily",
                                       goals: [.win], ranked: false,
                                       difficultyTier: min(3, max(0, run.lap - 1)),
                                       climb: run)
        }
        guard let active = activeChallenge else { return nil }
        switch active.mode {
        case .daily:
            let challenge = DailyChallenge.make(day: active.id, kind: active.gameKind)
            return ActiveChallengeInfo(mode: .daily, title: L("daily.title"),
                                       labelKey: active.ranked ? "daily.ranked" : "daily.practice",
                                       goals: challenge.goals, ranked: active.ranked,
                                       difficultyTier: challenge.difficultyTier,
                                       twist: DailyTwist.make(day: active.id))
        case .event:
            let event = DailyEvent.make(day: active.id)
            return ActiveChallengeInfo(mode: .event, title: L(event.titleKey),
                                       labelKey: active.ranked ? "daily.ranked" : "daily.practice",
                                       goals: event.goals, ranked: active.ranked,
                                       difficultyTier: event.difficultyTier)
        case .collection:
            guard let entry = CollectionCatalog.challenge(id: active.id) else { return nil }
            return ActiveChallengeInfo(mode: .collection,
                                       title: collectionTitle(entry.collection, entry.challenge),
                                       labelKey: "collection.attempt",
                                       goals: entry.challenge.goals,
                                       ranked: true,
                                       difficultyTier: entry.challenge.tier)
        case .weekly:
            guard let parsed = WeeklyPlan.parseStageID(active.id) else { return nil }
            let plan = WeeklyPlan.make(weekStart: parsed.weekStart)
            guard parsed.stage < plan.stages.count else { return nil }
            let stage = plan.stages[parsed.stage]
            return ActiveChallengeInfo(mode: .weekly,
                                       title: weeklyStageTitle(stage),
                                       labelKey: "weekly.attempt",
                                       goals: stage.goals,
                                       ranked: true,
                                       difficultyTier: stage.difficulty)
        case .puzzle:
            guard let puzzle = PuzzleCatalog.puzzle(id: active.id) else { return nil }
            return ActiveChallengeInfo(mode: .puzzle,
                                       title: puzzle.name,
                                       labelKey: "puzzle.attempt",
                                       goals: puzzle.goals,
                                       ranked: true,
                                       difficultyTier: puzzle.difficulty)
        case .climb:
            return nil
        }
    }

    private func weeklyStageTitle(_ stage: WeeklyStage) -> String {
        stage.isBoss ? LF("weekly.boss.title", L(stage.kind.titleKey))
                     : LF("weekly.stage.title", stage.number, L(stage.kind.titleKey))
    }

    private func collectionTitle(_ collection: CollectionDef,
                                 _ challenge: CollectionChallengeDef) -> String {
        "\(L(collection.titleKey)) · \(LF("collection.challenge", challenge.number))"
    }

    var dailyStarsToday: Int {
        dailyStars(on: today)
    }

    var dailyStarsPossible: Int { 25 }

    var dailyStreak: Int {
        GameKind.allCases.map {
            dailyState.displayStreak(kind: $0, today: today)
        }.max() ?? 0
    }

    var dailyChipText: String {
        dailyStreak > 0 ? LF("daily.chip.streak", dailyStreak) : L("action.daily")
    }

    // MARK: 오늘의 보물·임무·변형

    /// 진행 중인 일일 도전에만 붙는 변형. 이벤트·컬렉션·자유 플레이는 nil.
    var activeDailyTwist: DailyTwist? {
        guard let active = activeChallenge, active.mode == .daily else { return nil }
        return DailyTwist.make(day: active.id)
    }

    /// 현재 판의 보물 3장. 자유 플레이와 일일 도전에서만 표시한다.
    ///
    /// 카드 한 장마다 `isTreasure`가 불리므로 매번 시드를 섞지 않도록
    /// (날짜·게임·옵션) 키로 한 번만 만든 결과를 재사용한다.
    var currentTreasureHunt: TreasureHunt? {
        if let active = activeChallenge, active.mode != .daily { return nil }
        let huntDay = activeDailyDay ?? gameDay
        let huntKind = activeChallenge?.gameKind ?? kind
        let key = "\(huntDay)|\(huntKind.rawValue)|\(game.options.spiderSuits)"
            + "|\(game.options.klondikeDraw)"
        if treasureCacheKey == key { return treasureCache }
        let hunt = TreasureHunt.make(day: huntDay, kind: huntKind, options: game.options)
        treasureCacheKey = key
        treasureCache = hunt
        return hunt
    }

    var treasureCollectedCount: Int {
        currentTreasureHunt?.collectedCount(in: game) ?? 0
    }

    var treasureClaimed: Bool {
        guard let hunt = currentTreasureHunt else { return false }
        return dailyState.treasures[
            DailyState.treasureKey(day: hunt.day, kind: hunt.kind)] == true
    }

    func isTreasure(_ card: Card) -> Bool {
        guard !treasureClaimed, let hunt = currentTreasureHunt else { return false }
        return hunt.isTreasure(card)
    }

    var todayMissionPlan: MissionPlan { MissionPlan.make(day: today) }
    var todayMissionDay: MissionDay { dailyState.missionDay(today) }
    var missionRewardClaimed: Bool { dailyState.missionRewardDays.contains(today) }

    func missionProgress(_ kind: MissionKind) -> Int {
        todayMissionPlan.progress(kind, missions: todayMissionDay,
                                  daily: dailyState, today: today)
    }

    var missionsComplete: Bool {
        let plan = todayMissionPlan
        return plan.missions.allSatisfy { missionProgress($0.kind) >= $0.target }
    }

    var canHint: Bool {
        game.status == .playing && !(activeDailyTwist?.blocksHint ?? false)
    }

    // MARK: 주간 원정대

    var currentWeekStart: String { WeekClock.start(day: today) }
    var currentWeekEnd: String { WeekClock.end(start: currentWeekStart) }

    var weeklyPlan: WeeklyPlan { WeeklyPlan.make(weekStart: currentWeekStart) }

    var currentWeeklyRun: WeeklyRun {
        weeklyState.run(weekStart: currentWeekStart)
            ?? WeeklyRun(weekStart: currentWeekStart)
    }

    func weeklyStageResult(index: Int) -> DailyResult? {
        currentWeeklyRun.results[index]
    }

    func isActiveWeekly(stageIndex: Int) -> Bool {
        guard let active = activeChallenge, active.mode == .weekly,
              let parsed = WeeklyPlan.parseStageID(active.id) else { return false }
        return parsed.weekStart == currentWeekStart && parsed.stage == stageIndex
    }

    /// 이번 주 원정대의 다음 단계를 시작한다.
    func startWeeklyStage() {
        let weekStart = currentWeekStart
        let run = weeklyState.ensureRun(weekStart: weekStart)
        let plan = WeeklyPlan.make(weekStart: weekStart)
        guard !run.completed else {
            showMessage(L("msg.weekly.complete.already"))
            return
        }
        guard !run.failed else {
            showMessage(L("msg.weekly.failed"))
            return
        }
        guard run.stage < plan.stages.count else { return }
        if isActiveWeekly(stageIndex: run.stage) {
            showMessage(L("msg.challenge.inprogress"))
            showJourney = false
            return
        }
        let stage = plan.stages[run.stage]
        _ = abandonActiveChallenge()
        applyChallenge(mode: .weekly,
                       id: WeeklyPlan.stageID(weekStart: weekStart, stage: run.stage),
                       kind: stage.kind, seed: stage.seed,
                       options: stage.options, ranked: true)
        showMessage(LF("msg.weekly.started", stage.number))
        showJourney = false
        SoundPlayer.shared.play(.deal)
    }

    /// 실패한 원정대를 1단계부터 다시 시작한다.
    func restartWeeklyRun() {
        commitPendingLoss()
        weeklyState.restart(weekStart: currentWeekStart)
        saveChallenges()
        showJourney = false
        startWeeklyStage()
    }

    /// 결과 패널에서 바로 다음 단계로 넘어간다.
    func startNextWeeklyStage() {
        commitPendingLoss()
        showWin = false
        showLost = false
        startWeeklyStage()
    }

    // MARK: 시즌

    var seasonMonthStart: String { DailyClock.startOfMonth(today) }

    /// 이번 달 시즌 XP = 일일·이벤트 별 + 그 달 주간 별.
    func seasonXP(month monthStart: String) -> Int {
        let daily = DailyClock.days(inMonthOf: monthStart).reduce(0) {
            $0 + dailyState.dailyStars(on: $1)
        }
        return daily + weeklyState.stars(inMonthOf: monthStart)
    }

    var currentSeasonXP: Int { seasonXP(month: seasonMonthStart) }

    func isSeasonTierClaimed(_ tier: SeasonTier) -> Bool {
        seasonState.isClaimed(month: seasonMonthStart, tier: tier.index)
    }

    func canClaimSeasonTier(_ tier: SeasonTier) -> Bool {
        !isSeasonTierClaimed(tier) && currentSeasonXP >= tier.xp
    }

    func claimSeasonTier(_ tier: SeasonTier) {
        guard canClaimSeasonTier(tier) else { return }
        seasonState.claim(month: seasonMonthStart, tier: tier.index)
        saveChallenges()
        showMessage(LF("msg.season.claim", tier.stars))
        bump()
    }

    // MARK: 퍼즐 랩

    func puzzles(for kind: GameKind) -> [PuzzleDef] {
        PuzzleCatalog.puzzles(for: kind)
    }

    func puzzleResult(id: String) -> DailyResult? {
        puzzleState.result(id: id)
    }

    func isActivePuzzle(id: String) -> Bool {
        activeChallenge?.mode == .puzzle && activeChallenge?.id == id
    }

    func startPuzzle(id: String) {
        guard let puzzle = PuzzleCatalog.puzzle(id: id) else { return }
        if isActivePuzzle(id: id) {
            showMessage(L("msg.challenge.inprogress"))
            showJourney = false
            return
        }
        _ = abandonActiveChallenge()
        applyChallenge(mode: .puzzle, id: puzzle.id, kind: puzzle.kind,
                       seed: puzzle.seed, options: puzzle.options, ranked: true)
        showMessage(L("msg.puzzle.started"))
        showJourney = false
        SoundPlayer.shared.play(.deal)
    }

    // MARK: 여정 화면

    func openJourney(_ tab: JourneyTab) {
        journeyTab = tab
        showJourney = true
    }

    /// 지금 하는 모험으로 돌아간다.
    /// 모험 시트가 열려 있으면 닫아 판을 보이게 하고, 이미 판 위라면 해당 모험 목록을 연다.
    /// 일시정지한 등반은 단계를 다시 배분해 이어하고, 진행 중인 모험이 없으면 모험(주간)을 연다.
    func resumeActivePlay() {
        guard let info = activePlayInfo else {
            openJourney(.weekly)
            return
        }
        if showJourney || showDaily || showCollections || showStarClub {
            dismissPlaySheets()
            return
        }
        if info.mode == .climb, let run = climbState.run, run.active, run.paused {
            resumeClimb()
            return
        }
        openActivePlayHub()
    }

    /// 진행 중인 모험의 목록 화면을 연다. 주간·퍼즐·등반은 모험 시트, 수집은 컬렉션 시트.
    func openActivePlayHub() {
        switch activePlayInfo?.mode {
        case .weekly:
            openJourney(.weekly)
        case .puzzle:
            openJourney(.puzzles)
        case .climb:
            openJourney(.climb)
        case .collection:
            showCollections = true
        case .daily, .event:
            showDaily = true
        case nil:
            openJourney(.weekly)
        }
    }

    /// 보드 위에 겹친 모험 관련 시트를 닫아 현재 판을 보이게 한다.
    private func dismissPlaySheets() {
        showJourney = false
        showDaily = false
        showCollections = false
        showStarClub = false
        bump()
    }

    // MARK: 재도전

    /// 도전했지만 해결하지 못한 항목. 시작도 안 한 도전은 결과 키가 없어 빠진다.
    var retryItems: [RetryItem] {
        RetryCatalog.items(daily: dailyState,
                           collections: collectionState,
                           puzzles: puzzleState,
                           weeklyRun: currentWeeklyRun,
                           weekStart: currentWeekStart,
                           today: today)
    }

    /// 여정 탭 배지. 재도전 화면과 같은 요약에서 `failed` 버킷만 센다.
    /// 연습·만료는 기록을 바꿀 수 없으므로 배지에 넣지 않는다.
    var retryFailedCount: Int { RetrySummary(items: retryItems).count(.failed) }

    /// 오늘 연습할 수 있는 일일·이벤트 수.
    var retryPracticeCount: Int { RetrySummary(items: retryItems).count(.practice) }

    /// 이 항목이 지금 판으로 진행 중인지.
    func isActive(_ item: RetryItem) -> Bool {
        guard let active = activeChallenge else { return false }
        switch item.mode {
        case .daily:
            return active.mode == .daily && active.id == item.day
                && active.gameKind == item.kind
        case .event:
            return active.mode == .event && active.id == item.day
        case .collection:
            return active.mode == .collection && active.id == item.challengeID
        case .puzzle:
            return active.mode == .puzzle && active.id == item.challengeID
        case .weekly:
            guard active.mode == .weekly,
                  let parsed = WeeklyPlan.parseStageID(active.id) else { return false }
            return parsed.weekStart == currentWeekStart
        case .climb:
            return false
        }
    }

    /// 재도전 목록에서 고른 항목을 바로 시작한다.
    func performRetry(_ item: RetryItem) {
        guard item.isActionable else { return }
        showJourney = false
        switch item.action {
        case .practice:
            if item.mode == .event {
                startEvent(day: item.day)
            } else {
                startDaily(kind: item.kind, day: item.day)
            }
        case .retry:
            if item.mode == .collection {
                startCollectionChallenge(id: item.challengeID)
            } else if item.mode == .puzzle {
                startPuzzle(id: item.challengeID)
            }
        case .weeklyRestart:
            restartWeeklyRun()
        case .expired:
            break
        }
    }

    // MARK: 별 클럽

    var totalStars: Int {
        dailyState.totalStars
            + collectionState.totalStars
            + weeklyState.totalStars
            + seasonState.totalStars
            + albumState.stars
            + puzzleState.totalStars
    }
    var starLevel: Int { StarClub.level(for: totalStars) }
    var starHonor: Int { StarClub.honor(for: totalStars) }

    var weeklyStars: Int { weeklyState.totalStars }
    var albumStars: Int { albumState.stars }
    var puzzleStars: Int { puzzleState.totalStars }
    var seasonBonusStars: Int { seasonState.totalStars }

    var availableTableKeys: [String] {
        tableKeys.filter { StarClub.isUnlocked(table: $0, stars: totalStars) }
    }

    var availableBackKeys: [String] {
        backKeys.filter { StarClub.isUnlocked(back: $0, stars: totalStars) }
    }

    /// 현재 선택값이 잠겨 있어도 Picker가 깨지지 않게 목록에 남긴다.
    var tableOptions: [String] {
        var keys = availableTableKeys
        if !keys.contains(settings.table) { keys.append(settings.table) }
        return keys
    }

    var backOptions: [String] {
        var keys = availableBackKeys
        if !keys.contains(settings.back) { keys.append(settings.back) }
        return keys
    }

    func achievementStatus(id: String) -> AchievementStatus? {
        AchievementCatalog.status(id: id, stats: stats, daily: dailyState,
                                  achievements: achievementState)
    }

    func achievementStatuses() -> [AchievementStatus] {
        AchievementCatalog.statuses(stats: stats, daily: dailyState,
                                    achievements: achievementState)
    }

    // MARK: 타이머

    private func startTimer() {
        timer?.invalidate()
        guard game.status == .playing else { return }
        let clock = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // 첫 이동 전에는 시간을 세지 않는다.
                guard self.hasStartedClock else { return }
                self.elapsed += 1
                if let limit = self.activeDailyTwist?.timeLimit,
                   self.elapsed > limit,
                   self.game.status == .playing {
                    self.game.status = .lost
                    self.showMessage(L("msg.twist.timeout"))
                    self.checkOutcome()
                }
            }
        }
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: 입력

    func tap(pile: PileID, index: Int) {
        guard game.status == .playing else { return }
        hint = nil
        if pile.kind == .stock {
            tapStock()
            return
        }
        switch kind {
        case .pyramid: pyramidTap(pile)
        case .triPeaks: triPeaksTap(pile)
        default: standardTap(pile: pile, index: index)
        }
    }

    func tapStock() {
        // 피라미드는 다른 카드를 먼저 고른 뒤 스톡 맨 위를 누르면 짝을 맞춘다.
        // 아무것도 고르지 않았거나 스톡이 비었으면 1장 넘긴다.
        if kind == .pyramid, selection != nil,
           let pyramid = game as? Pyramid, pyramid.isAvailable(PileID(.stock, 0)) {
            pyramidTap(PileID(.stock, 0))
        } else {
            drawStock()
        }
    }

    func doubleTap(pile: PileID, index: Int) {
        guard game.status == .playing else { return }
        hint = nil
        switch kind {
        case .pyramid, .triPeaks:
            // 한 번 누를 때 이미 처리했다(킹 제거 또는 짝 선택).
            return
        default:
            if pile.kind == .stock {
                drawStock()
                return
            }
            guard let target = game.autoMoveTarget(from: pile, at: index) else {
                SoundPlayer.shared.play(.invalid)
                showMessage(L("msg.invalid"))
                return
            }
            let before = game.snapshot()
            if game.performMove(from: pile, at: index, to: target) {
                undoStack.append(before)
                trimUndo()
                SoundPlayer.shared.play(.place)
                finishAction()
            } else {
                SoundPlayer.shared.play(.invalid)
                showMessage(L("msg.invalid"))
            }
        }
    }

    private func pyramidTap(_ pile: PileID) {
        guard let pyramid = game as? Pyramid else { return }
        guard pyramid.isAvailable(pile), pyramid.topCard(pile) != nil else { return }

        if let current = selection?.pile, current != pile {
            let before = game.snapshot()
            if pyramid.removePair(current, pile) {
                undoStack.append(before)
                trimUndo()
                SoundPlayer.shared.play(.place)
                finishAction()
                return
            }
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.pyramid.pair"))
            // 새 카드 선택으로 넘어간다.
        }

        if let current = selection, current.pile == pile {
            selection = nil
            bump()
            return
        }

        guard let card = pyramid.topCard(pile) else { return }
        if card.rank == .king {
            let before = game.snapshot()
            if pyramid.removePair(pile, nil) {
                undoStack.append(before)
                trimUndo()
                SoundPlayer.shared.play(.place)
                finishAction()
            }
            return
        }
        selection = Selection(pile: pile, index: 0)
        message = L("msg.select")
        SoundPlayer.shared.play(.select)
        bump()
    }

    private func triPeaksTap(_ pile: PileID) {
        guard let tri = game as? TriPeaks, pile.kind == .peak else { return }
        guard tri.canPlay(slot: pile.index) else {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.tripeaks.invalid"))
            return
        }
        let before = game.snapshot()
        if tri.play(slot: pile.index) {
            undoStack.append(before)
            trimUndo()
            SoundPlayer.shared.play(.place)
            finishAction()
        }
    }

    private func standardTap(pile: PileID, index: Int) {
        if let current = selection {
            if current.pile == pile && current.index == index {
                selection = nil
                bump()
                return
            }
            if let run = game.movableRun(from: current.pile, at: current.index),
               game.canDrop(run, from: current.pile, to: pile) {
                let before = game.snapshot()
                if game.performMove(from: current.pile, at: current.index, to: pile) {
                    undoStack.append(before)
                    trimUndo()
                    SoundPlayer.shared.play(.place)
                    finishAction()
                    return
                }
            }
            // 옮기지 못하면 새 카드를 선택할 수 있는지 본다.
            if game.isSelectable(pile, at: index) {
                selection = Selection(pile: pile, index: index)
                SoundPlayer.shared.play(.select)
                bump()
            } else {
                SoundPlayer.shared.play(.invalid)
                showMessage(L("msg.invalid"))
            }
            return
        }

        if game.isSelectable(pile, at: index) {
            selection = Selection(pile: pile, index: index)
            message = nil
            SoundPlayer.shared.play(.select)
            bump()
        }
    }

    func move(from: PileID, index: Int, to: PileID) {
        guard game.status == .playing, from != to else { return }
        guard let run = game.movableRun(from: from, at: index),
              game.canDrop(run, from: from, to: to) else {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.invalid"))
            return
        }
        let before = game.snapshot()
        if game.performMove(from: from, at: index, to: to) {
            undoStack.append(before)
            trimUndo()
            SoundPlayer.shared.play(.place)
            finishAction()
        }
    }

    func drawStock() {
        guard game.status == .playing else { return }
        hint = nil
        if kind == .spider, let spider = game as? Spider, !spider.canDealStock {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.spider.empty"))
            return
        }
        let before = game.snapshot()
        game.drawFromStock()
        guard game.piles != before.piles || game.score != before.score else {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.turn.stock"))
            return
        }
        undoStack.append(before)
        trimUndo()
        SoundPlayer.shared.play(.draw)
        finishAction()
    }

    // MARK: 힌트·실행 취소

    func showHint() {
        guard game.status == .playing else { return }
        if activeDailyTwist?.blocksHint == true {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.twist.noHint"))
            return
        }
        if isClimbing, climbState.run?.stageHint == 0 {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.climb.nohint"))
            return
        }
        guard let found = game.hint() else {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.hint.none"))
            return
        }
        switch found.action {
        case .none:
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.hint.none"))
        case .stock:
            usedHintThisGame = true
            if isClimbing { spendClimbHint() }
            SoundPlayer.shared.play(.hint)
            showMessage(L("msg.hint.stock"))
            hint = found
            scheduleHintClear()
        case .move:
            usedHintThisGame = true
            if isClimbing { spendClimbHint() }
            SoundPlayer.shared.play(.hint)
            showMessage(L("msg.hint"))
            hint = found
            scheduleHintClear()
        }
        bump()
    }

    private func scheduleHintClear() {
        let token = UUID()
        hintToken = token
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, self.hintToken == token else { return }
            self.hint = nil
            self.bump()
        }
    }

    func undo() {
        let wasLost = game.status == .lost
        guard game.status == .playing || wasLost else { return }
        if wasLost, !pendingLoss { return }
        if activeDailyTwist?.blocksUndo == true {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.twist.noUndo"))
            return
        }
        // 패배를 되살릴 때는 등반 실행 취소 예산을 쓰지 않는다.
        if !wasLost, isClimbing, climbState.run?.stageUndo == 0 {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.climb.noundo"))
            return
        }

        let snapshot: GameSnapshot?
        if wasLost, let recovery = lossRecovery {
            snapshot = recovery
            lossRecovery = nil
            _ = undoStack.popLast()
        } else {
            snapshot = undoStack.popLast()
        }
        guard let snapshot else {
            SoundPlayer.shared.play(.invalid)
            showMessage(L("msg.undo.empty"))
            return
        }
        game.restore(snapshot)
        selection = nil
        hint = nil
        message = nil
        if wasLost {
            // 패배는 아직 기록하지 않았으므로 실행 취소로 판을 되살린다.
            pendingLoss = false
            outcomeRecorded = false
            lastChallengeSummary = nil
            showLost = false
            startTimer()
        }
        usedUndoThisGame = true
        if isClimbing, !wasLost { spendClimbUndo() }
        SoundPlayer.shared.play(.undo)
        save()
        bump()
    }

    var canUndo: Bool {
        if activeDailyTwist?.blocksUndo == true { return false }
        if game.status == .lost {
            // 패배 패널을 닫기 전에는 등반 예산과 무관하게 한 번 되살릴 수 있다.
            return pendingLoss && (lossRecovery != nil || !undoStack.isEmpty)
        }
        guard !undoStack.isEmpty else { return false }
        if isClimbing, climbState.run?.stageUndo == 0 { return false }
        if let run = climbState.run, run.active, !isClimbing { return false }
        return game.status == .playing
    }

    // MARK: 마무리 판정

    private func trimUndo() {
        if undoStack.count > 200 {
            undoStack.removeFirst(undoStack.count - 200)
        }
    }

    private func finishAction() {
        if game.moves > 0 { hasStartedClock = true }
        selection = nil
        hint = nil
        if settings.autoMoveEnabled { autoMoveSafeCards() }
        if settings.autoFinishEnabled { autoFinishIfPossible() }
        recordTreasure(active: activeChallenge)
        checkOutcome()
        save()
        bump()
    }

    /// 파운데이션으로 올릴 수 있는 카드 더미(클론다이크·프리셀).
    private func autoFoundationSources() -> [PileID] {
        switch kind {
        case .klondike:
            return [PileID(.waste, 0)] + (0..<7).map { PileID(.tableau, $0) }
        case .freeCell:
            return (0..<8).map { PileID(.tableau, $0) }
                + (0..<4).map { PileID(.freeCell, $0) }
        case .yukon:
            return (0..<7).map { PileID(.tableau, $0) }
        default:
            return []
        }
    }

    private func foundationRank(of suit: Suit) -> Int {
        for f in 0..<4 {
            if let top = game.topCard(PileID(.foundation, f)), top.suit == suit {
                return top.rank.rawValue
            }
        }
        return 0
    }

    /// 반대색 파운데이션이 충분히 올라와 있어, 올려도 열 배치를 막지 않는 카드인지.
    private func isSafeToFoundation(_ card: Card) -> Bool {
        if card.rank == .ace || card.rank == .two { return true }
        let needed = card.rank.rawValue - 1
        for suit in Suit.allCases where suit.isRed != card.suit.isRed {
            if foundationRank(of: suit) < needed { return false }
        }
        return true
    }

    /// 안전한 카드만 파운데이션으로 자동 이동한다(한 번에 묶어 실행 취소 1회).
    func autoMoveSafeCards() {
        guard game.status == .playing else { return }
        if kind == .golf {
            autoMoveForcedGolf()
            return
        }
        guard !autoFoundationSources().isEmpty else { return }
        let before = game.snapshot()
        var movedAny = false
        var guardCount = 0
        while guardCount < 40 && game.status == .playing {
            guardCount += 1
            var moved = false
            for source in autoFoundationSources() {
                guard let top = game.topCard(source), top.isFaceUp,
                      isSafeToFoundation(top) else { continue }
                for f in 0..<4 {
                    let target = PileID(.foundation, f)
                    if game.canDrop([top], from: source, to: target) {
                        if game.performMove(from: source,
                                            at: game.count(source) - 1, to: target) {
                            moved = true
                            movedAny = true
                        }
                        break
                    }
                }
                if moved { break }
            }
            if !moved { break }
        }
        if movedAny {
            undoStack.append(before)
            trimUndo()
            SoundPlayer.shared.play(.place)
        }
    }

    /// 골프: 스톡이 비었고 합법적인 카드 이동이 하나뿐일 때 자동으로 둔다.
    private func autoMoveForcedGolf() {
        guard game.count(PileID(.stock, 0)) == 0 else { return }
        let before = game.snapshot()
        let waste = PileID(.waste, 0)
        var movedAny = false
        var guardCount = 0
        while guardCount < 40 && game.status == .playing {
            guardCount += 1
            guard let top = game.topCard(waste) else { break }
            var choices: [Int] = []
            for column in 0..<Golf.columns {
                let id = PileID(.tableau, column)
                guard let card = game.topCard(id),
                      abs(card.rank.rawValue - top.rank.rawValue) == 1 else { continue }
                choices.append(column)
            }
            guard choices.count == 1, let column = choices.first else { break }
            let source = PileID(.tableau, column)
            guard game.performMove(from: source, at: game.count(source) - 1, to: waste) else {
                break
            }
            movedAny = true
        }
        if movedAny {
            undoStack.append(before)
            trimUndo()
            SoundPlayer.shared.play(.place)
        }
    }

    /// 파운데이션으로만 끝까지 올릴 수 있으면(=이미 이긴 판) 한 번에 클리어한다.
    func autoFinishIfPossible() {
        guard game.status == .playing else { return }
        switch kind {
        case .yukon:
            autoFinishYukon()
        case .golf:
            autoFinishGolf()
        default:
            guard !autoFoundationSources().isEmpty else { return }
            let probe = GameFactory.make(kind: kind, seed: game.seed, options: game.options)
            probe.restore(game.snapshot())
            guard drainFoundations(probe) && probe.status == .won else { return }

            let before = game.snapshot()
            if drainFoundations(game) {
                undoStack.append(before)
                trimUndo()
                SoundPlayer.shared.play(.place)
            }
        }
    }

    /// 유콘: 전 카드가 앞면인 종반이면 승리 수순을 탐색해 한 번에 적용한다.
    /// 탐색하지 못하면 파운데이션 배출만 시도한다.
    private func autoFinishYukon() {
        let remaining = (0..<Yukon.columns).reduce(0) {
            $0 + game.count(PileID(.tableau, $1))
        }
        if remaining <= 26, let moves = YukonFinisher.finishMoves(game), !moves.isEmpty {
            let before = game.snapshot()
            var applied = true
            for move in moves {
                let ok: Bool
                switch move {
                case .toFoundation(let column, let index):
                    ok = applyYukonFoundation(column: column, index: index)
                case .toColumn(let from, let index, let to):
                    ok = game.performMove(from: PileID(.tableau, from), at: index,
                                          to: PileID(.tableau, to))
                }
                if !ok { applied = false; break }
            }
            if applied && game.status == .won {
                undoStack.append(before)
                trimUndo()
                SoundPlayer.shared.play(.place)
            } else {
                game.restore(before)
            }
            return
        }

        let probe = GameFactory.make(kind: .yukon, seed: game.seed, options: game.options)
        probe.restore(game.snapshot())
        guard drainFoundations(probe) && probe.status == .won else { return }
        let before = game.snapshot()
        if drainFoundations(game) {
            undoStack.append(before)
            trimUndo()
            SoundPlayer.shared.play(.place)
        }
    }

    private func applyYukonFoundation(column: Int, index: Int) -> Bool {
        for f in 0..<4 {
            if game.performMove(from: PileID(.tableau, column), at: index,
                                to: PileID(.foundation, f)) {
                return true
            }
        }
        return false
    }

    /// 골프: 남은 열을 모두 걷어낼 순서가 있으면 한 번에 클리어한다.
    private func autoFinishGolf() {
        guard let order = GolfFinisher.clearOrder(game), !order.isEmpty else { return }
        let before = game.snapshot()
        let waste = PileID(.waste, 0)
        var applied = true
        for column in order {
            let source = PileID(.tableau, column)
            guard game.performMove(from: source, at: game.count(source) - 1, to: waste) else {
                applied = false
                break
            }
        }
        if applied && game.status == .won {
            undoStack.append(before)
            trimUndo()
            SoundPlayer.shared.play(.place)
        } else {
            game.restore(before)
        }
    }

    @discardableResult
    private func drainFoundations(_ target: BaseGame) -> Bool {
        var movedAny = false
        var guardCount = 0
        while guardCount < 200 && target.status == .playing {
            guardCount += 1
            var moved = false
            for source in autoFoundationSources() {
                guard let top = target.topCard(source), top.isFaceUp else { continue }
                for f in 0..<4 {
                    let foundation = PileID(.foundation, f)
                    if target.canDrop([top], from: source, to: foundation) {
                        if target.performMove(from: source,
                                              at: target.count(source) - 1,
                                              to: foundation) {
                            moved = true
                            movedAny = true
                        }
                        break
                    }
                }
                if moved { break }
            }
            if !moved { break }
        }
        return movedAny
    }

    private func checkOutcome() {
        switch game.status {
        case .won:
            stopTimer()
            if !outcomeRecorded {
                outcomeRecorded = true
                let active = activeChallenge
                let before = unlockedIDs()
                stats.recordWin(kind, options: game.options,
                                score: game.score, time: elapsed)

                let clean = !usedUndoThisGame
                if clean { achievementState.cleanWins += 1 }

                recordTwist(active: active)
                if isClimbing {
                    finishClimbStageWin()
                } else {
                    finishChallenge()
                }
                unlockAlbumCard()
                updateMissions(active: active, won: true,
                               clean: clean, noHint: !usedHintThisGame)
                showWin = true
                SoundPlayer.shared.play(.win)
                Self.write(stats, to: Self.statsURL)
                if clean { Self.write(achievementState, to: Self.achievementsURL) }
                announceAchievements(since: before)
                try? FileManager.default.removeItem(at: Self.saveURL)
            }
        case .lost:
            stopTimer()
            if !outcomeRecorded {
                outcomeRecorded = true
                pendingLoss = true
                lossRecovery = undoStack.last
                lastChallengeSummary = evaluateChallenge()
                showLost = true
                SoundPlayer.shared.play(.lose)
            }
        case .playing:
            break
        }
    }

    // MARK: 보물·변형·임무 기록

    /// 승리할 때마다 앨범 카드 한 장을 연다. 52장을 다 모으면 더 열지 않는다.
    private func unlockAlbumCard() {
        let suitsBefore = albumState.rewardedSuits
        guard let card = albumState.unlockNext() else { return }
        lastAlbumCard = card
        if albumState.complete {
            showMessage(L("msg.album.complete"))
        } else if albumState.rewardedSuits.count > suitsBefore.count {
            showMessage(LF("msg.album.suit", L(card.suit.nameKey)))
        }
        Self.write(albumState, to: Self.albumURL)
    }

    private func treasureHunt(for active: ActiveChallenge?) -> TreasureHunt? {
        if let active, active.mode != .daily { return nil }
        let day = active?.id ?? gameDay
        let gameKind = active?.gameKind ?? kind
        return TreasureHunt.make(day: day, kind: gameKind, options: game.options)
    }

    private func recordTreasure(active: ActiveChallenge?) {
        guard let hunt = treasureHunt(for: active),
              hunt.collectedCount(in: game) >= TreasureHunt.count else { return }
        let key = DailyState.treasureKey(day: hunt.day, kind: hunt.kind)
        guard dailyState.treasures[key] != true else { return }
        dailyState.recordTreasure(day: hunt.day, kind: hunt.kind)
        showMessage(L("msg.treasure.done"))
        saveChallenges()
    }

    private func recordTwist(active: ActiveChallenge?) {
        guard let active, active.mode == .daily, active.ranked,
              game.status == .won else { return }
        let twist = DailyTwist.make(day: active.id)
        guard twist.isMet(won: true, elapsed: elapsed,
                          usedUndo: usedUndoThisGame,
                          usedHint: usedHintThisGame) else { return }
        guard dailyState.twists[active.id] != true else { return }
        dailyState.recordTwist(day: active.id)
        showMessage(L("msg.twist.done"))
        saveChallenges()
    }

    private func updateMissions(active: ActiveChallenge?, won: Bool,
                                clean: Bool, noHint: Bool) {
        let day = today
        var entry = dailyState.missionDay(day)
        entry.finished += 1
        if won {
            entry.wins += 1
            if clean { entry.cleanWins += 1 }
            if noHint { entry.noHintWins += 1 }
            if let active {
                if active.mode == .daily, active.id == day { entry.dailyWins += 1 }
                if active.mode == .event, active.id == day { entry.eventWins += 1 }
            }
        }
        entry.score += game.score
        dailyState.setMissionDay(entry, for: day)

        let plan = MissionPlan.make(day: day)
        if !dailyState.missionRewardDays.contains(day) {
            let done = plan.missions.allSatisfy {
                plan.progress($0.kind, missions: entry,
                              daily: dailyState, today: day) >= $0.target
            }
            if done {
                dailyState.missionRewardDays.insert(day)
                showMessage(L("msg.mission.done"))
            }
        }
        saveChallenges()
    }

    /// 진행 중인 도전을 평가해 요약만 만든다. 전적에는 아직 쓰지 않는다.
    /// 패배는 결과 패널을 닫을 때 `commitPendingLoss()`가 확정한다.
    private func evaluateChallenge() -> ChallengeSummary? {
        if activeChallenge == nil, let run = climbState.run, run.active {
            let outcome: DailyOutcome = game.status == .won ? .won : .lost
            return climbChallengeSummary(run: run, outcome: outcome,
                                         score: run.score, elapsed: elapsed)
        }
        guard let active = activeChallenge else { return nil }
        let goals: [DailyGoal]
        let result: DailyResult
        let title: String
        let labelKey: String

        switch active.mode {
        case .daily:
            let challenge = DailyChallenge.make(day: active.id, kind: active.gameKind)
            goals = challenge.goals
            result = challenge.evaluate(game: game, elapsed: elapsed,
                                        usedUndo: usedUndoThisGame,
                                        usedHint: usedHintThisGame)
            title = L("daily.title")
            labelKey = active.ranked ? "daily.ranked" : "daily.practice"
        case .event:
            let event = DailyEvent.make(day: active.id)
            goals = event.goals
            result = event.evaluate(game: game, elapsed: elapsed,
                                    usedUndo: usedUndoThisGame,
                                    usedHint: usedHintThisGame)
            title = L(event.titleKey)
            labelKey = active.ranked ? "daily.ranked" : "daily.practice"
        case .collection:
            guard let entry = CollectionCatalog.challenge(id: active.id) else {
                return nil
            }
            goals = entry.challenge.goals
            result = entry.challenge.evaluate(game: game, elapsed: elapsed,
                                              usedUndo: usedUndoThisGame,
                                              usedHint: usedHintThisGame)
            title = collectionTitle(entry.collection, entry.challenge)
            labelKey = "collection.attempt"
        case .weekly:
            guard let parsed = WeeklyPlan.parseStageID(active.id) else {
                return nil
            }
            let plan = WeeklyPlan.make(weekStart: parsed.weekStart)
            guard parsed.stage < plan.stages.count else {
                return nil
            }
            let stage = plan.stages[parsed.stage]
            goals = stage.goals
            result = stage.evaluate(game: game, elapsed: elapsed,
                                    usedUndo: usedUndoThisGame,
                                    usedHint: usedHintThisGame)
            title = weeklyStageTitle(stage)
            labelKey = "weekly.attempt"
        case .puzzle:
            guard let puzzle = PuzzleCatalog.puzzle(id: active.id) else {
                return nil
            }
            goals = puzzle.goals
            result = puzzle.evaluate(game: game, elapsed: elapsed,
                                     usedUndo: usedUndoThisGame,
                                     usedHint: usedHintThisGame)
            title = puzzle.name
            labelKey = "puzzle.attempt"
        case .climb:
            return nil
        }

        var summary = ChallengeSummary(mode: active.mode,
                                       id: active.id,
                                       kind: active.gameKind,
                                       title: title,
                                       labelKey: labelKey,
                                       goals: goals,
                                       result: result,
                                       ranked: active.ranked)
        if let hunt = treasureHunt(for: active) {
            summary.treasureCount = hunt.collectedCount(in: game)
            summary.treasureClaimed = dailyState.treasures[
                DailyState.treasureKey(day: hunt.day, kind: hunt.kind)] == true
        }
        if active.mode == .daily {
            summary.twist = DailyTwist.make(day: active.id)
            summary.twistMet = dailyState.twists[active.id] == true
        }
        if active.mode == .weekly, let parsed = WeeklyPlan.parseStageID(active.id) {
            // 실제 기록 전에 복사본으로 결과를 미리 반영해 패널의 완료·실패 표시를 맞춘다.
            var preview = weeklyState
            let run = preview.record(weekStart: parsed.weekStart, stage: parsed.stage,
                                     result: result)
            summary.weeklyStage = parsed.stage + 1
            summary.weeklyTotal = WeeklyPlan.stageCount
            summary.weeklyCompleted = run.completed
            summary.weeklyFailed = run.failed
            summary.weeklyChestStars = run.chestStars
        }
        if active.mode == .puzzle, let puzzle = PuzzleCatalog.puzzle(id: active.id) {
            summary.puzzlePar = puzzle.parMoves
        }
        return summary
    }

    /// 도전 결과를 전적에 확정하고 활성 도전을 끝낸다.
    private func commitChallenge(_ summary: ChallengeSummary?) {
        guard let active = activeChallenge else { return }
        if let summary {
            if active.ranked || active.mode == .collection {
                storeChallengeResult(active: active, result: summary.result)
            }
            lastChallengeSummary = summary
        }
        activeChallenge = nil
    }

    /// 승리 시 도전을 바로 확정한다.
    private func finishChallenge() {
        commitChallenge(evaluateChallenge())
    }

    /// 지연해 둔 패배를 지금 확정한다. 결과 패널 닫기·새 판·도전 전환 시 호출한다.
    private func commitPendingLoss() {
        guard pendingLoss else { return }
        pendingLoss = false
        lossRecovery = nil
        showLost = false
        let active = activeChallenge
        let before = unlockedIDs()
        stats.recordLoss(kind, options: game.options)
        commitChallenge(lastChallengeSummary)
        if isClimbing, applyClimbLoss() {
            lastChallengeSummary = climbSummaryFromRecord()
        }
        updateMissions(active: active, won: false,
                       clean: false, noHint: !usedHintThisGame)
        Self.write(stats, to: Self.statsURL)
        announceAchievements(since: before)
        try? FileManager.default.removeItem(at: Self.saveURL)
        bump()
    }

    /// 결과 패널을 닫는다. 패배는 이 시점에 전적에 남는다.
    func closeResultPanel() {
        commitPendingLoss()
        if climbState.run?.active == true, game.status != .playing {
            climbState.pendingOffer = []
            showWin = false
            showLost = false
            startClimbStage()
            return
        }
        showWin = false
        showLost = false
    }

    private func unlockedIDs() -> Set<String> {
        Set(achievementStatuses().filter(\.unlocked).map(\.id))
    }

    private func announceAchievements(since before: Set<String>) {
        let newly = achievementStatuses().filter {
            $0.unlocked && !before.contains($0.id)
        }
        guard let first = newly.first else { return }

        achievementToastID = first.id
        let token = UUID()
        achievementToastToken = token
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, self.achievementToastToken == token else { return }
            self.achievementToastID = nil
        }
    }

    // MARK: 메시지

    func showMessage(_ text: String) {
        message = text
        let token = UUID()
        messageToken = token
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard let self, self.messageToken == token else { return }
            self.message = nil
        }
    }

    // MARK: 표시 도우미

    var score: Int { game.score }
    var moves: Int { game.moves }
    var status: GameStatus { game.status }

    /// 현재 판의 난이도(0=쉬움 … 3=전문가). 진행 중 옵션을 그대로 반영한다.
    var currentDifficultyTier: Int { difficultyTier(for: kind) }

    /// 지정한 게임의 난이도. 다른 게임은 설정의 기본 옵션으로 계산한다.
    func difficultyTier(for kind: GameKind) -> Int {
        let options = kind == self.kind
            ? game.options
            : GameOptions(klondikeDraw: settings.klondikeDraw,
                          spiderSuits: settings.spiderSuits)
        return GameDifficulty.tier(for: kind, options: options)
    }

    var elapsedText: String {
        let minutes = elapsed / 60
        let seconds = elapsed % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var bestScore: Int { stats.stat(kind).bestScore }

    var progressFraction: Double {
        switch kind {
        case .klondike:
            let total = (0..<4).reduce(0) { $0 + game.count(PileID(.foundation, $1)) }
            return Double(total) / 52.0
        case .freeCell:
            let total = (0..<4).reduce(0) { $0 + game.count(PileID(.foundation, $1)) }
            return Double(total) / 52.0
        case .spider:
            let total = (0..<8).reduce(0) { $0 + game.count(PileID(.foundation, $1)) }
            return Double(total) / 104.0
        case .pyramid:
            let left = (0..<Pyramid.slotCount).filter { !game.pile(PileID(.pyramid, $0)).isEmpty }.count
            return Double(28 - left) / 28.0
        case .triPeaks:
            let left = (0..<TriPeaks.slotCount).filter { !game.pile(PileID(.peak, $0)).isEmpty }.count
            return Double(28 - left) / 28.0
        case .golf:
            let left = (0..<Golf.columns).reduce(0) { $0 + game.count(PileID(.tableau, $1)) }
            return Double(35 - left) / 35.0
        case .yukon:
            let total = (0..<4).reduce(0) { $0 + game.count(PileID(.foundation, $1)) }
            return Double(total) / 52.0
        }
    }

    func bump() {
        revision &+= 1
    }
}
