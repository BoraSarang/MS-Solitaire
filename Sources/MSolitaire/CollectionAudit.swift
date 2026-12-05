// CollectionAudit.swift — 컬렉션 80도전의 시드가 실제로 풀리는지 감사한다.
//
// `--audit-collections`는 각 도전의 해시 시드를 먼저 풀어 보고, 한도 안에
// 풀리지 않으면 주변 시드를 차례로 시험해 승리가 확인된 시드를 찾는다.
// 결과는 표준 출력에 Swift 사전 조각으로 찍고, `docs/collection-seeds.json`에도 쓴다.

import Foundation
import MSolitaireKit

enum CollectionAudit {
    struct Entry {
        let id: String
        let kind: GameKind
        let options: GameOptions
        let originalSeed: UInt64
        var verifiedSeed: UInt64
        var solved: Bool
        var attempts: Int
        var nodes: Int
        var seconds: Double
    }

    /// 감사에 쓰는 탐색 한도. 너무 낮으면 실제로 풀리는 판도 놓친다.
    static let fullNodeLimit = 500_000
    /// 주변 시드를 훑을 때 쓰는 빠른 한도. 게임마다 탐색 비용이 달라 따로 둔다.
    static func probeLimit(for kind: GameKind) -> Int {
        switch kind {
        case .pyramid: return 80_000
        case .triPeaks: return 80_000
        case .klondike: return 250_000
        case .freeCell: return 160_000
        case .spider: return 300_000
        case .golf: return 80_000
        case .yukon: return 250_000
        }
    }
    static func maxAttempts(for kind: GameKind, options: GameOptions) -> Int {
        switch kind {
        case .klondike: return options.klondikeDraw == 3 ? 240 : 120
        case .freeCell: return 96
        case .spider: return 96
        case .pyramid: return 96
        case .triPeaks: return 96
        case .golf: return 96
        case .yukon: return 96
        }
    }

    static func run(_ args: [String]) -> Int32 {
        setvbuf(stdout, nil, _IONBF, 0)
        if args.contains("--audit-probe") { return probe() }
        if args.contains("--list-challenges") {
            for collection in CollectionCatalog.all {
                for challenge in collection.challenges {
                    print("\(challenge.id)\t\(challenge.kind.rawValue)\t"
                        + "draw \(challenge.options.klondikeDraw)\t"
                        + "suits \(challenge.options.spiderSuits)\t"
                        + "tier \(challenge.tier)\tseed \(challenge.seed)")
                }
            }
            return 0
        }
        if let index = args.firstIndex(of: "--print-deal"), index + 2 < args.count {
            let kind = GameKind(rawValue: args[index + 1]) ?? .freeCell
            let seed = UInt64(args[index + 2]) ?? 1
            let game = GameFactory.make(kind: kind, seed: seed, options: .standard)
            for pile in game.piles where !pile.cards.isEmpty {
                let cards = pile.cards.map { "\($0.rank.label)\($0.suit.symbol)" }
                print("\(pile.id): \(cards.joined(separator: " "))")
            }
            return 0
        }
        if let index = args.firstIndex(of: "--solve-one"), index + 3 < args.count {
            let kind = GameKind(rawValue: args[index + 1]) ?? .freeCell
            let seed = UInt64(args[index + 2]) ?? 1
            let limit = Int(args[index + 3]) ?? fullNodeLimit
            let extra = index + 4 < args.count ? Int(args[index + 4]) : nil
            let options = GameOptions(klondikeDraw: kind == .klondike ? (extra ?? 1) : 1,
                                      spiderSuits: kind == .spider ? (extra ?? 1) : 1)
            let report = Solvability.solve(kind: kind, seed: seed,
                                           options: options, nodeLimit: limit)
            print("solve \(kind.rawValue) seed \(seed) -> \(report.solved) nodes \(report.nodes) depth \(report.depth) \(String(format: "%.2fs", report.elapsed))")
            return report.solved ? 0 : 1
        }
        if let index = args.firstIndex(of: "--layout-scan"), index + 3 < args.count {
            let suits = Int(args[index + 1]) ?? 4
            let start = UInt64(args[index + 2]) ?? 1
            let count = Int(args[index + 3]) ?? 20_000
            for offset in 0..<count {
                let seed = start &+ UInt64(offset)
                let deck = Deck.shuffled(Deck.spider(suits: suits), seed: seed)
                var cursor = 0
                var pairs = 0
                var longRuns = 0
                for column in 0..<10 {
                    let size = column < 4 ? 6 : 5
                    let cards = Array(deck[cursor..<(cursor + size)])
                    cursor += size
                    var run = 1
                    for i in 1..<cards.count {
                        let lower = cards[i - 1]
                        let upper = cards[i]
                        if lower.suit == upper.suit,
                           lower.rank.rawValue == upper.rank.rawValue + 1 {
                            pairs += 1
                            run += 1
                            longRuns += run
                        } else {
                            run = 1
                        }
                    }
                }
                print("\(seed) \(pairs) \(longRuns)")
            }
            return 0
        }
        if let index = args.firstIndex(of: "--scan"), index + 4 < args.count {
            let kind = GameKind(rawValue: args[index + 1]) ?? .spider
            let start = UInt64(args[index + 2]) ?? 1
            let count = Int(args[index + 3]) ?? 100
            let limit = Int(args[index + 4]) ?? 200_000
            let extra = index + 5 < args.count ? (Int(args[index + 5]) ?? 1) : 1
            let options = GameOptions(klondikeDraw: kind == .klondike ? extra : 1,
                                      spiderSuits: kind == .spider ? extra : 1)
            var wins: [UInt64] = []
            for offset in 0..<count {
                let seed = start &+ UInt64(offset)
                let report = Solvability.solve(kind: kind, seed: seed,
                                               options: options, nodeLimit: limit)
                if report.solved {
                    wins.append(seed)
                    print("WIN seed \(seed) nodes \(report.nodes) \(String(format: "%.2fs", report.elapsed))")
                }
            }
            print("SCAN \(kind.rawValue) \(optionLabel(options)) seeds \(start)…\(start &+ UInt64(count - 1)) → \(wins.count) wins: \(wins)")
            return wins.isEmpty ? 1 : 0
        }
        if args.contains("--audit-puzzles") {
            let penalty = args.firstIndex(of: "--depth-penalty").flatMap { i in
                i + 1 < args.count ? Int(args[i + 1]) : nil
            } ?? 0
            return auditPuzzles(depthPenalty: penalty)
        }
        if args.contains("--audit-goals") {
            let penalty = args.firstIndex(of: "--depth-penalty").flatMap { i in
                i + 1 < args.count ? Int(args[i + 1]) : nil
            } ?? 0
            return auditGoals(depthPenalty: penalty)
        }
        if let index = args.firstIndex(of: "--audit-collections"), index + 1 < args.count {
            // 종류를 골라 감사한다. 예: --audit-collections pyramid,triPeaks
            let kinds = Set(args[index + 1].split(separator: ",")
                .compactMap { GameKind(rawValue: String($0)) })
            if !kinds.isEmpty { return audit(kinds: kinds) }
        }
        return audit()
    }

    // MARK: 퍼즐 재생 감사

    /// 퍼즐 시드가 실제 엔진에서 풀리는지 확인한다. 솔버가 찾은 이동을
    /// 해당 게임 엔진에 그대로 재생해 승리·이동 수·par 달성 가능성을 본다.
    private static func auditPuzzles(depthPenalty: Int = 0) -> Int32 {
        setvbuf(stdout, nil, _IONBF, 0)
        let puzzles = PuzzleCatalog.all
        print("PUZZLE AUDIT — \(puzzles.count) puzzles, depthPenalty \(depthPenalty)")
        var failures = 0
        var replayable = 0

        for (index, puzzle) in puzzles.enumerated() {
            let label = String(format: "[%2d/%2d] %-22@", index + 1,
                               puzzles.count, puzzle.id as NSString)
            let begin = Date()
            let report = Solvability.solveWithSteps(kind: puzzle.kind,
                                                    seed: puzzle.seed,
                                                    options: puzzle.options,
                                                    nodeLimit: 1_000_000,
                                                    depthPenalty: depthPenalty)
            let seconds = Date().timeIntervalSince(begin)
            guard report.solved, !report.steps.isEmpty else {
                failures += 1
                print("\(label) FAIL solve \(report.solved) steps \(report.steps.count) "
                    + "nodes \(report.nodes) \(String(format: "%.2fs", seconds))")
                continue
            }
            replayable += 1
            let game = GameFactory.make(kind: puzzle.kind, seed: puzzle.seed,
                                        options: puzzle.options)
            let error = replayPath(report.steps, on: game)
            let parOK = game.status == .won && game.moves <= puzzle.parMoves
            if let error {
                failures += 1
                print("\(label) FAIL \(error)")
            } else {
                let slack = puzzle.parMoves - game.moves
                print("\(label) WIN moves \(game.moves) / par \(puzzle.parMoves) "
                    + "(\(slack >= 0 ? "+" : "")\(slack)) "
                    + "nodes \(report.nodes) \(String(format: "%.2fs", seconds))")
                print("\(label)      \(histogram(report.steps))")
            }
            if !parOK, error == nil {
                print("\(label) WARN par \(puzzle.parMoves) < 해답 \(game.moves)")
            }
            fflush(stdout)
        }

        print("")
        print("RESULT — replay \(replayable)/\(puzzles.count), failures \(failures)")
        return failures == 0 ? 0 : 1
    }

    // MARK: 이동 목표 감사

    /// 컬렉션 목표 중 `.moves`가 붙은 판만 솔버 경로를 실제 엔진에 재생해
    /// 목표 이동 수가 승리 경로보다 낮지 않은지 확인한다.
    private static func auditGoals(depthPenalty: Int = 0) -> Int32 {
        setvbuf(stdout, nil, _IONBF, 0)
        var entries: [(challenge: CollectionChallengeDef, limit: Int)] = []
        for collection in CollectionCatalog.all {
            for challenge in collection.challenges {
                for goal in challenge.goals {
                    if case .moves(let limit) = goal {
                        entries.append((challenge, limit))
                    }
                }
            }
        }
        print("GOAL AUDIT — \(entries.count) challenges with moves goal, "
            + "depthPenalty \(depthPenalty)")
        var failures = 0
        var replayable = 0

        for (index, entry) in entries.enumerated() {
            let challenge = entry.challenge
            let label = String(format: "[%2d/%2d] %-22@", index + 1,
                               entries.count, challenge.id as NSString)
            let begin = Date()
            let report = Solvability.solveWithSteps(kind: challenge.kind,
                                                    seed: challenge.seed,
                                                    options: challenge.options,
                                                    nodeLimit: 1_000_000,
                                                    depthPenalty: depthPenalty)
            let seconds = Date().timeIntervalSince(begin)
            guard report.solved, !report.steps.isEmpty else {
                failures += 1
                print("\(label) FAIL solve \(report.solved) steps \(report.steps.count) "
                    + "nodes \(report.nodes) \(String(format: "%.2fs", seconds))")
                continue
            }
            replayable += 1
            let game = GameFactory.make(kind: challenge.kind, seed: challenge.seed,
                                        options: challenge.options)
            if let error = replayPath(report.steps, on: game) {
                failures += 1
                print("\(label) FAIL \(error)")
            } else {
                let slack = entry.limit - game.moves
                print("\(label) WIN moves \(game.moves) / goal \(entry.limit) "
                    + "(\(slack >= 0 ? "+" : "")\(slack)) "
                    + "nodes \(report.nodes) \(String(format: "%.2fs", seconds))")
                print("\(label)      \(histogram(report.steps))")
                if game.moves > entry.limit {
                    print("\(label) WARN goal \(entry.limit) < 해답 \(game.moves)")
                }
            }
            fflush(stdout)
        }

        print("")
        print("RESULT — replay \(replayable)/\(entries.count), failures \(failures)")
        return failures == 0 ? 0 : 1
    }

    /// 경로의 수 종류별 개수. 파운데이션 이동 52회는 필수 최소치다.
    private static func histogram(_ steps: [SolverStep]) -> String {
        var counts: [String: Int] = [:]
        for step in steps {
            let key: String
            switch step.kind {
            case .draw: key = "draw"
            case .recycle: key = "recycle"
            case .wasteToFoundation: key = "w→F"
            case .wasteToColumn: key = "w→C"
            case .columnToFoundation: key = "C→F"
            case .columnToColumn: key = "C→C"
            case .cellToFoundation: key = "cell→F"
            case .cellToColumn: key = "cell→C"
            case .columnToCell: key = "C→cell"
            case .pyramidRemove: key = "pyramid"
            case .peakToWaste: key = "peak→W"
            case .stockDeal: key = "deal"
            }
            counts[key, default: 0] += 1
        }
        let keys = ["draw", "recycle", "deal", "w→F", "C→F", "cell→F",
                    "w→C", "C→C", "cell→C", "C→cell", "pyramid", "peak→W"]
        let parts = keys.compactMap { key -> String? in
            guard let count = counts[key], count > 0 else { return nil }
            return "\(key) \(count)"
        }
        return parts.isEmpty ? "없음" : parts.joined(separator: " · ")
    }

    /// 경로 전체를 엔진에 재생하고 승리·이동 수 일치까지 확인한다.
    private static func replayPath(_ steps: [SolverStep], on game: BaseGame) -> String? {
        for (stepIndex, step) in steps.enumerated() {
            if let reason = replay(step, on: game) {
                return "step \(stepIndex + 1)/\(steps.count) \(step): \(reason)"
            }
        }
        if game.status != .won {
            return "재생 후 상태 \(game.status) (moves \(game.moves))"
        }
        if game.moves != steps.count {
            return "이동 수 불일치: engine \(game.moves) vs path \(steps.count)"
        }
        return nil
    }

    /// 솔버의 한 수를 실제 엔진에 적용한다. 실패하면 사유를 돌려준다.
    private static func replay(_ step: SolverStep, on game: BaseGame) -> String? {
        let waste = PileID(.waste, 0)
        let stock = PileID(.stock, 0)
        switch step.kind {
        case .draw:
            guard !game.pile(stock).isEmpty else { return "빈 스톡에서 드로우" }
            let before = game.moves
            game.drawFromStock()
            return game.moves == before + 1 ? nil : "드로우 거부"
        case .recycle:
            guard game.pile(stock).isEmpty, !game.pile(waste).isEmpty else {
                return "재순환 조건 불일치"
            }
            let before = game.moves
            game.drawFromStock()
            return game.moves == before + 1 ? nil : "재순환 거부"
        case .wasteToFoundation(let foundation):
            let index = game.pile(waste).count - 1
            guard index >= 0 else { return "빈 웨이스트" }
            return game.performMove(from: waste, at: index,
                                    to: PileID(.foundation, foundation))
                ? nil : "performMove 거부"
        case .wasteToColumn(let column):
            let index = game.pile(waste).count - 1
            guard index >= 0 else { return "빈 웨이스트" }
            return game.performMove(from: waste, at: index,
                                    to: PileID(.tableau, column))
                ? nil : "performMove 거부"
        case .columnToFoundation(let column, let foundation):
            let index = game.pile(PileID(.tableau, column)).count - 1
            guard index >= 0 else { return "빈 열" }
            return game.performMove(from: PileID(.tableau, column), at: index,
                                    to: PileID(.foundation, foundation))
                ? nil : "performMove 거부"
        case .columnToColumn(let from, let count, let to):
            let size = game.pile(PileID(.tableau, from)).count
            let index = size - count
            guard index >= 0 else { return "열 범위 밖" }
            return game.performMove(from: PileID(.tableau, from), at: index,
                                    to: PileID(.tableau, to))
                ? nil : "performMove 거부"
        case .cellToFoundation(let cell, let foundation):
            let id = PileID(.freeCell, cell)
            let index = game.pile(id).count - 1
            guard index >= 0 else { return "빈 셀" }
            return game.performMove(from: id, at: index,
                                    to: PileID(.foundation, foundation))
                ? nil : "performMove 거부"
        case .cellToColumn(let cell, let column):
            let id = PileID(.freeCell, cell)
            let index = game.pile(id).count - 1
            guard index >= 0 else { return "빈 셀" }
            return game.performMove(from: id, at: index,
                                    to: PileID(.tableau, column))
                ? nil : "performMove 거부"
        case .columnToCell(let column, let cell):
            let id = PileID(.tableau, column)
            let index = game.pile(id).count - 1
            guard index >= 0 else { return "빈 열" }
            return game.performMove(from: id, at: index,
                                    to: PileID(.freeCell, cell))
                ? nil : "performMove 거부"
        case .pyramidRemove(let slots, let stockTop, let wasteTop):
            guard let pyramid = game as? Pyramid else { return "피라미드 게임 아님" }
            let slotIDs = slots.map { PileID(.pyramid, $0) }
            let ok: Bool
            switch (slotIDs.count, stockTop, wasteTop) {
            case (2, false, false):
                ok = pyramid.removePair(slotIDs[0], slotIDs[1])
            case (1, true, false):
                ok = pyramid.removePair(slotIDs[0], stock)
            case (1, false, true):
                ok = pyramid.removePair(slotIDs[0], waste)
            case (0, true, true):
                ok = pyramid.removePair(stock, waste)
            case (1, false, false):
                ok = pyramid.removePair(slotIDs[0], nil)
            case (0, true, false):
                ok = pyramid.removePair(stock, nil)
            case (0, false, true):
                ok = pyramid.removePair(waste, nil)
            default:
                return "피라미드 수 조합 오류 slots \(slots) "
                    + "stock \(stockTop) waste \(wasteTop)"
            }
            return ok ? nil : "removePair 거부"
        case .peakToWaste(let slot):
            guard let triPeaks = game as? TriPeaks else { return "트라이픽스 게임 아님" }
            return triPeaks.play(slot: slot) ? nil : "play 거부"
        case .stockDeal:
            guard let spider = game as? Spider else { return "스파이더 게임 아님" }
            let before = spider.pile(stock).count
            spider.drawFromStock()
            return spider.pile(stock).count == before - 10 ? nil : "스톡 딜 거부"
        }
    }

    // MARK: 빠른 장비 점검

    private static func probe() -> Int32 {
        setvbuf(stdout, nil, _IONBF, 0)
        let cases: [(GameKind, GameOptions)] = [
            (.pyramid, .standard),
            (.triPeaks, .standard),
            (.freeCell, .standard),
            (.klondike, GameOptions(klondikeDraw: 1, spiderSuits: 1)),
            (.klondike, GameOptions(klondikeDraw: 3, spiderSuits: 1)),
            (.spider, GameOptions(klondikeDraw: 1, spiderSuits: 1)),
            (.spider, GameOptions(klondikeDraw: 1, spiderSuits: 2)),
            (.spider, GameOptions(klondikeDraw: 1, spiderSuits: 4)),
        ]
        print("SOLVER PROBE — seed 1…5 · nodeLimit \(fullNodeLimit)")
        for (kind, options) in cases {
            var wins = 0
            var totalNodes = 0
            var totalSeconds = 0.0
            for seed in UInt64(1)...5 {
                let report = Solvability.solve(kind: kind, seed: seed,
                                               options: options,
                                               nodeLimit: fullNodeLimit)
                if report.solved { wins += 1 }
                totalNodes += report.nodes
                totalSeconds += report.elapsed
                print(String(format: "  %-10@ %-8@ seed %-3llu : %@  nodes %7d  %.2fs",
                             kind.rawValue as NSString,
                             optionLabel(options) as NSString,
                             seed,
                             (report.solved ? "WIN " : "----") as NSString,
                             report.nodes,
                             report.elapsed))
            }
            print(String(format: "  → %@ %@ %d/5 wins · nodes %d · %.2fs",
                         kind.rawValue as NSString,
                         optionLabel(options) as NSString,
                         wins, totalNodes, totalSeconds))
        }
        fflush(stdout)
        return 0
    }

    // MARK: 본 감사

    private static func audit(kinds: Set<GameKind>? = nil) -> Int32 {
        setvbuf(stdout, nil, _IONBF, 0)
        let challenges = CollectionCatalog.all.flatMap(\.challenges)
            .filter { kinds?.contains($0.kind) ?? true }
        print("COLLECTION AUDIT — \(challenges.count) challenges")
        var entries: [Entry] = []
        var usedSeeds = Set<UInt64>()
        var failures = 0

        for (index, challenge) in challenges.enumerated() {
            let begin = Date()
            let attemptsAllowed = maxAttempts(for: challenge.kind, options: challenge.options)
            var seed = challenge.seed
            var solved = false
            var nodes = 0
            var attempts = 0
            var verified = challenge.seed

            for attempt in 0...attemptsAllowed {
                attempts = attempt + 1
                let candidate = challenge.seed &+ UInt64(attempt)
                if candidate == 0 { continue }
                if usedSeeds.contains(candidate) { continue }
                let report = Solvability.solve(kind: challenge.kind, seed: candidate,
                                               options: challenge.options,
                                               nodeLimit: attempt == 0
                                                ? fullNodeLimit
                                                : probeLimit(for: challenge.kind))
                nodes += report.nodes
                if report.solved {
                    // 빠른 한도에서 찾은 해는 전체 한도로 한 번 더 확인한다.
                    if attempt > 0 {
                        let verify = Solvability.solve(kind: challenge.kind,
                                                       seed: candidate,
                                                       options: challenge.options,
                                                       nodeLimit: fullNodeLimit)
                        nodes += verify.nodes
                        guard verify.solved else { continue }
                    }
                    solved = true
                    seed = candidate
                    verified = candidate
                    break
                }
                if attempt >= attemptsAllowed { break }
            }

            if solved { usedSeeds.insert(seed) }
            let seconds = Date().timeIntervalSince(begin)
            let entry = Entry(id: challenge.id, kind: challenge.kind,
                              options: challenge.options,
                              originalSeed: challenge.seed,
                              verifiedSeed: verified, solved: solved,
                              attempts: attempts, nodes: nodes, seconds: seconds)
            entries.append(entry)
            if !solved { failures += 1 }
            print(String(format: "[%2d/%2d] %-24@ %-9@ %@  seed %llu%@  tries %d  nodes %d  %.2fs",
                         index + 1, challenges.count,
                         challenge.id as NSString,
                         challenge.kind.rawValue as NSString,
                         (solved ? "WIN " : "FAIL") as NSString,
                         verified,
                         (verified == challenge.seed ? " (original)" : " (replaced)") as NSString,
                         attempts, nodes, seconds))
            fflush(stdout)
            if (index + 1) % 10 == 0 { writeJSON(entries) }
        }

        print("")
        print("RESULT — solved \(entries.count - failures)/\(entries.count), failures \(failures)")
        writeOverrides(entries)
        return failures == 0 ? 0 : 1
    }

    private static func optionLabel(_ options: GameOptions) -> String {
        if options.spiderSuits != 1 { return "spider\(options.spiderSuits)" }
        if options.klondikeDraw == 3 { return "draw3" }
        return ""
    }

    private static func writeOverrides(_ entries: [Entry]) {
        let changed = entries.filter { $0.solved && $0.verifiedSeed != $0.originalSeed }
        print("VERIFIED SEEDS (\(entries.filter(\.solved).count)/\(entries.count)) — replaced \(changed.count)")
        print("static let verifiedSeeds: [String: UInt64] = [")
        for entry in entries where entry.solved {
            print("    \"\(entry.id)\": \(entry.verifiedSeed),")
        }
        print("]")

        writeJSON(entries)
    }

    private static func writeJSON(_ entries: [Entry]) {
        let url = URL(fileURLWithPath: "docs/collection-seeds.json")
        // 일부 종류만 감사해도 기존 결과를 잃지 않도록 파일과 합친다.
        var merged: [String: [String: Any]] = [:]
        if let data = try? Data(contentsOf: url),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            for item in existing {
                if let id = item["id"] as? String { merged[id] = item }
            }
        }
        for entry in entries {
            merged[entry.id] = [
                "id": entry.id,
                "kind": entry.kind.rawValue,
                "draw": entry.options.klondikeDraw,
                "suits": entry.options.spiderSuits,
                "originalSeed": String(entry.originalSeed),
                "verifiedSeed": String(entry.verifiedSeed),
                "solved": entry.solved,
                "attempts": entry.attempts,
                "nodes": entry.nodes,
                "seconds": entry.seconds,
            ]
        }
        let order = CollectionCatalog.all.flatMap(\.challenges).map(\.id)
        let json = order.compactMap { merged[$0] }
        if let data = try? JSONSerialization.data(withJSONObject: json,
                                                  options: [.prettyPrinted, .sortedKeys]) {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try? data.write(to: url)
        }
    }
}
