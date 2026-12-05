// Solvability.swift — 컬렉션 시드 감사용 결정론적 솔버.
//
// 이 파일은 화면과 무관하게 같은 시드·옵션의 판을 실제 규칙으로 탐색한다.
// "풀 수 있음"을 보장하기 위한 감사 도구이므로, 찾은 해답이 없으면
// 해당 시드는 감사에서 탈락시킨다. 완전 증명(불가능 판정)은 목표가 아니다.

import Foundation

public struct SolveReport: Sendable {
    public let solved: Bool
    public let nodes: Int
    public let depth: Int
    public let elapsed: TimeInterval
    /// 승리까지의 수. 솔버가 이동 기록을 내보내지 않는 게임은 빈 배열이다.
    public let steps: [SolverStep]

    public init(solved: Bool, nodes: Int, depth: Int, elapsed: TimeInterval,
                steps: [SolverStep] = []) {
        self.solved = solved
        self.nodes = nodes
        self.depth = depth
        self.elapsed = elapsed
        self.steps = steps
    }
}

/// 솔버가 찾은 한 수. 실제 엔진으로 그대로 재생할 수 있도록 화면과 무관한
/// 더미 인덱스만 담는다.
public struct SolverStep: Sendable, Hashable, CustomStringConvertible {
    public enum Kind: Sendable, Hashable {
        case draw
        case recycle
        case wasteToFoundation(foundation: Int)
        case wasteToColumn(column: Int)
        case columnToFoundation(column: Int, foundation: Int)
        case columnToColumn(from: Int, count: Int, to: Int)
        // 프리셀
        case cellToFoundation(cell: Int, foundation: Int)
        case cellToColumn(cell: Int, column: Int)
        case columnToCell(column: Int, cell: Int)
        // 피라미드: 슬롯·스톡·웨이스트에서 짝(또는 King 단독)을 걷어낸다.
        case pyramidRemove(slots: [Int], stock: Bool, waste: Bool)
        // 트라이픽스: 피크 슬롯 카드를 웨이스트로 옮긴다.
        case peakToWaste(slot: Int)
        // 스파이더: 스톡 10장 딜.
        case stockDeal
    }

    public let kind: Kind

    public init(_ kind: Kind) { self.kind = kind }

    public var description: String {
        switch kind {
        case .draw: return "draw"
        case .recycle: return "recycle"
        case .wasteToFoundation(let f): return "waste→foundation[\(f)]"
        case .wasteToColumn(let c): return "waste→column[\(c)]"
        case .columnToFoundation(let c, let f): return "column[\(c)]→foundation[\(f)]"
        case .columnToColumn(let from, let count, let to):
            return "column[\(from)]×\(count)→column[\(to)]"
        case .cellToFoundation(let c, let f): return "cell[\(c)]→foundation[\(f)]"
        case .cellToColumn(let c, let col): return "cell[\(c)]→column[\(col)]"
        case .columnToCell(let col, let c): return "column[\(col)]→cell[\(c)]"
        case .pyramidRemove(let slots, let stock, let waste):
            var parts = slots.map { "pyramid[\($0)]" }
            if stock { parts.append("stock") }
            if waste { parts.append("waste") }
            return parts.joined(separator: "+") + " 제거"
        case .peakToWaste(let slot): return "peak[\(slot)]→waste"
        case .stockDeal: return "stock deal"
        }
    }
}

/// 골프 전용 솔버. 열 최상단 카드만 웨이스트로 걷어낼 수 있고,
/// 스톡은 한 번만 넘긴다. 카드 35장을 모두 걷으면 승리다.
private final class GolfSolver {
    private struct State: Hashable {
        var columns: [[UInt8]]
        var waste: UInt8
        var stock: [UInt8]
    }

    private let seed: UInt64
    private let nodeLimit: Int
    private var nodes = 0
    private var visited: Set<State> = []
    private var solved = false
    private var depth = 0

    init(seed: UInt64, nodeLimit: Int) {
        self.seed = seed
        self.nodeLimit = nodeLimit
    }

    func run() -> SearchResult {
        let deck = Deck.shuffled(Deck.make(), seed: seed).map(cardCode)
        var columns = Array(repeating: [UInt8](), count: 7)
        var index = 0
        for column in 0..<7 {
            for _ in 0..<5 {
                columns[column].append(deck[index])
                index += 1
            }
        }
        let waste = deck[index]
        index += 1
        let stock = Array(deck[index...])
        search(State(columns: columns, waste: waste, stock: stock), depth: 0)
        return SearchResult(solved: solved, nodes: nodes, depth: depth)
    }

    private func search(_ state: State, depth current: Int) {
        if solved || nodes >= nodeLimit { return }
        nodes += 1
        if state.columns.allSatisfy(\.isEmpty) {
            solved = true
            depth = current
            return
        }
        guard visited.insert(state).inserted else { return }
        // 열 → 웨이스트. 랭크가 1 차이 나는 카드만.
        for column in 0..<7 {
            guard let top = state.columns[column].last else { continue }
            guard abs(cardRank(top) - cardRank(state.waste)) == 1 else { continue }
            var next = state
            next.columns[column].removeLast()
            next.waste = top
            search(next, depth: current + 1)
            if solved { return }
        }
        // 스톡 → 웨이스트. 한 장씩만.
        if let top = state.stock.last {
            var next = state
            next.stock.removeLast()
            next.waste = top
            search(next, depth: current + 1)
        }
    }
}

public enum Solvability {
    /// 기본 노드 한도. 감사에서는 시드마다 이 한도 안에 승리가 나와야 한다.
    public static let defaultNodeLimit = 400_000

    public static func solve(kind: GameKind, seed: UInt64,
                             options: GameOptions = .standard,
                             nodeLimit: Int = defaultNodeLimit) -> SolveReport {
        let begin = Date()
        let solved: Bool
        let nodes: Int
        let depth: Int
        switch kind {
        case .pyramid:
            let result = PyramidSolver(seed: seed, nodeLimit: nodeLimit).run()
            (solved, nodes, depth) = (result.solved, result.nodes, result.depth)
        case .triPeaks:
            let result = TriPeaksSolver(seed: seed, nodeLimit: nodeLimit).run()
            (solved, nodes, depth) = (result.solved, result.nodes, result.depth)
        case .freeCell:
            let result = FreeCellSolver(seed: seed, nodeLimit: nodeLimit).run()
            (solved, nodes, depth) = (result.solved, result.nodes, result.depth)
        case .klondike:
            let result = KlondikeSolver(seed: seed, options: options,
                                        nodeLimit: nodeLimit).run()
            (solved, nodes, depth) = (result.solved, result.nodes, result.depth)
        case .spider:
            let result = SpiderSolver(seed: seed, options: options,
                                      nodeLimit: nodeLimit).run()
            (solved, nodes, depth) = (result.solved, result.nodes, result.depth)
        case .golf:
            let result = GolfSolver(seed: seed, nodeLimit: nodeLimit).run()
            (solved, nodes, depth) = (result.solved, result.nodes, result.depth)
        case .yukon:
            // 유콘은 아직 감사 솔버가 없다. 컬렉션 감사 대상에도 넣지 않는다.
            (solved, nodes, depth) = (false, 0, 0)
        }
        return SolveReport(solved: solved, nodes: nodes, depth: depth,
                           elapsed: Date().timeIntervalSince(begin))
    }

    /// `solve`와 같지만 승리까지의 이동을 함께 돌려준다. 5게임 모두 지원한다.
    /// `depthPenalty`는 클론다이크에서 탐색 우선순위의 수 길이 감점으로만 쓰인다.
    /// 0이면 기존 점수만 쓰고, 크게 잡으면 짧은 경로를 먼저 찾는다.
    public static func solveWithSteps(kind: GameKind, seed: UInt64,
                                      options: GameOptions = .standard,
                                      nodeLimit: Int = defaultNodeLimit,
                                      depthPenalty: Int = 0) -> SolveReport {
        let begin = Date()
        let result: SearchResult
        switch kind {
        case .pyramid:
            result = PyramidSolver(seed: seed, nodeLimit: nodeLimit,
                                   recordSteps: true).run()
        case .triPeaks:
            result = TriPeaksSolver(seed: seed, nodeLimit: nodeLimit,
                                    recordSteps: true).run()
        case .freeCell:
            result = FreeCellSolver(seed: seed, nodeLimit: nodeLimit,
                                    recordSteps: true).run()
        case .klondike:
            result = KlondikeSolver(seed: seed, options: options,
                                    nodeLimit: nodeLimit, recordSteps: true,
                                    depthPenalty: depthPenalty).run()
        case .spider:
            result = SpiderSolver(seed: seed, options: options,
                                  nodeLimit: nodeLimit, recordSteps: true).run()
        case .golf:
            result = GolfSolver(seed: seed, nodeLimit: nodeLimit).run()
        case .yukon:
            result = SearchResult(solved: false, nodes: 0, depth: 0)
        }
        return SolveReport(solved: result.solved, nodes: result.nodes,
                           depth: result.depth,
                           elapsed: Date().timeIntervalSince(begin),
                           steps: result.steps)
    }
}

// MARK: - 공통 카드 표현

@inline(__always) private func cardCode(_ card: Card) -> UInt8 {
    UInt8(card.suit.rawValue * 13 + card.rank.rawValue - 1)
}
@inline(__always) private func cardRank(_ code: UInt8) -> Int { Int(code % 13) + 1 }
@inline(__always) private func cardSuit(_ code: UInt8) -> Int { Int(code / 13) }
@inline(__always) private func cardIsRed(_ code: UInt8) -> Bool {
    let suit = cardSuit(code)
    return suit == 1 || suit == 2
}

private struct SearchResult {
    let solved: Bool
    let nodes: Int
    let depth: Int
    var steps: [SolverStep] = []

    init(solved: Bool, nodes: Int, depth: Int, steps: [SolverStep] = []) {
        self.solved = solved
        self.nodes = nodes
        self.depth = depth
        self.steps = steps
    }
}

/// 점수 내림차순 최대 힙. 베스트퍼스트 탐색에 쓴다.
private struct MaxHeap<Element> {
    private var items: [(score: Int, value: Element)] = []

    var isEmpty: Bool { items.isEmpty }
    var count: Int { items.count }

    mutating func push(_ value: Element, score: Int) {
        items.append((score, value))
        var i = items.count - 1
        while i > 0 {
            let parent = (i - 1) / 2
            if items[parent].score >= items[i].score { break }
            items.swapAt(parent, i)
            i = parent
        }
    }

    mutating func pop() -> Element? {
        guard !items.isEmpty else { return nil }
        if items.count == 1 { return items.removeLast().value }
        let top = items[0].value
        items[0] = items.removeLast()
        var i = 0
        while true {
            let left = i * 2 + 1
            let right = left + 1
            var best = i
            if left < items.count && items[left].score > items[best].score {
                best = left
            }
            if right < items.count && items[right].score > items[best].score {
                best = right
            }
            if best == i { break }
            items.swapAt(i, best)
            i = best
        }
        return top
    }
}

// MARK: - 피라미드

private final class PyramidSolver {
    private struct State: Hashable {
        var mask: UInt32
        var stock: [UInt8]   // 아래 → 위
        var waste: [UInt8]   // 아래 → 위
        var passes: UInt8
    }

    private enum Source: Hashable {
        case slot(Int)
        case stock
        case waste
    }

    private let seed: UInt64
    private let nodeLimit: Int
    private let recordSteps: Bool
    private var nodes = 0
    private var visited: Set<State> = []
    private var bestDepth = 0
    /// 현재 탐색 경로. 성공 시 승리 경로로 남는다.
    private var steps: [SolverStep.Kind] = []

    init(seed: UInt64, nodeLimit: Int, recordSteps: Bool = false) {
        self.seed = seed
        self.nodeLimit = nodeLimit
        self.recordSteps = recordSteps
    }

    func run() -> SearchResult {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        // cardRank()는 0…51 코드를 기대하므로 랭크 원값이 아니라 카드 코드로 저장한다.
        slotRanks = Array(deck[0..<Pyramid.slotCount]).map(cardCode)
        var mask: UInt32 = 0
        for i in 0..<Pyramid.slotCount { mask |= (1 << UInt32(i)) }
        let stock = Array(deck[Pyramid.slotCount...]).map(cardCode)
        let initial = State(mask: mask, stock: stock, waste: [], passes: 0)
        visited.reserveCapacity(min(nodeLimit, 120_000))
        let solved = dfs(initial, depth: 0)
        let recorded = recordSteps ? steps.map(SolverStep.init) : []
        return SearchResult(solved: solved, nodes: nodes, depth: bestDepth,
                            steps: recorded)
    }

    /// 한 수를 경로에 쌓고 하위 탐색을 시도한다. 실패하면 되돌린다.
    private func attempt(_ step: SolverStep.Kind, _ next: State, depth: Int) -> Bool {
        steps.append(step)
        if dfs(next, depth: depth + 1) { return true }
        steps.removeLast()
        return false
    }

    private func dfs(_ state: State, depth: Int) -> Bool {
        if state.mask == 0 {
            bestDepth = max(bestDepth, depth)
            return true
        }
        nodes += 1
        if nodes > nodeLimit { return false }
        if !visited.insert(state).inserted { return false }
        if depth > bestDepth { bestDepth = depth }

        // 1) 피라미드 안에서만 처리하는 수를 먼저 둔다(스톡·웨이스트를 아낀다).
        let slots = availableSlots(state.mask)
        if trySlotMoves(state, slots: slots, depth: depth) { return true }

        // 2) 스톡·웨이스트를 쓰는 수.
        if trySideMoves(state, slots: slots, depth: depth) { return true }

        // 3) 스톡 넘기기.
        if !state.stock.isEmpty {
            var next = state
            let card = next.stock.removeLast()
            next.waste.append(card)
            if attempt(.draw, next, depth: depth) { return true }
        }

        // 4) 웨이스트 재순환(총 3패스).
        if state.stock.isEmpty && !state.waste.isEmpty && state.passes < 2 {
            var next = state
            next.stock = state.waste.reversed()
            next.waste = []
            next.passes += 1
            if attempt(.recycle, next, depth: depth) { return true }
        }
        return false
    }

    private func availableSlots(_ mask: UInt32) -> [Int] {
        var result: [Int] = []
        for i in 0..<Pyramid.slotCount where mask & (1 << UInt32(i)) != 0 {
            let children = Pyramid.children(of: i)
            if children.allSatisfy({ mask & (1 << UInt32($0)) == 0 }) {
                result.append(i)
            }
        }
        return result
    }

    private func rank(of source: Source, in state: State) -> Int? {
        switch source {
        case .slot(let i):
            guard state.mask & (1 << UInt32(i)) != 0 else { return nil }
            let children = Pyramid.children(of: i)
            guard children.allSatisfy({ state.mask & (1 << UInt32($0)) == 0 }) else {
                return nil
            }
            return cardRank(slotCard(i))
        case .stock:
            return state.stock.last.map(cardRank)
        case .waste:
            return state.waste.last.map(cardRank)
        }
    }

    private var slotRanks: [UInt8] = []

    /// 슬롯 카드는 덱 배분 순서로 고정되어 있다.
    private func slotCard(_ index: Int) -> UInt8 { slotRanks[index] }

    private func trySlotMoves(_ state: State, slots: [Int], depth: Int) -> Bool {
        // King 단독 제거.
        for i in slots where slotCard(i) % 13 == 12 {
            var next = state
            next.mask &= ~(1 << UInt32(i))
            let step = SolverStep.Kind.pyramidRemove(slots: [i], stock: false, waste: false)
            if attempt(step, next, depth: depth) { return true }
        }
        // 피라미드끼리 합 13.
        for a in 0..<slots.count {
            for b in (a + 1)..<slots.count {
                if rankOfSlot(slots[a]) + rankOfSlot(slots[b]) == 13 {
                    var next = state
                    next.mask &= ~(1 << UInt32(slots[a]))
                    next.mask &= ~(1 << UInt32(slots[b]))
                    let step = SolverStep.Kind.pyramidRemove(
                        slots: [slots[a], slots[b]], stock: false, waste: false)
                    if attempt(step, next, depth: depth) { return true }
                }
            }
        }
        return false
    }

    private func trySideMoves(_ state: State, slots: [Int], depth: Int) -> Bool {
        let stockRank = state.stock.last.map(cardRank)
        let wasteRank = state.waste.last.map(cardRank)

        // 스톡/웨이스트 King.
        if stockRank == 13 {
            var next = state
            _ = next.stock.popLast()
            let step = SolverStep.Kind.pyramidRemove(slots: [], stock: true, waste: false)
            if attempt(step, next, depth: depth) { return true }
        }
        if wasteRank == 13 {
            var next = state
            _ = next.waste.popLast()
            let step = SolverStep.Kind.pyramidRemove(slots: [], stock: false, waste: true)
            if attempt(step, next, depth: depth) { return true }
        }

        // 슬롯 + 스톡/웨이스트.
        for i in slots {
            let value = rankOfSlot(i)
            if let stockRank, value + stockRank == 13 {
                var next = state
                next.mask &= ~(1 << UInt32(i))
                _ = next.stock.popLast()
                let step = SolverStep.Kind.pyramidRemove(slots: [i], stock: true, waste: false)
                if attempt(step, next, depth: depth) { return true }
            }
            if let wasteRank, value + wasteRank == 13 {
                var next = state
                next.mask &= ~(1 << UInt32(i))
                _ = next.waste.popLast()
                let step = SolverStep.Kind.pyramidRemove(slots: [i], stock: false, waste: true)
                if attempt(step, next, depth: depth) { return true }
            }
        }

        // 스톡 + 웨이스트.
        if let stockRank, let wasteRank, stockRank + wasteRank == 13 {
            var next = state
            _ = next.stock.popLast()
            _ = next.waste.popLast()
            let step = SolverStep.Kind.pyramidRemove(slots: [], stock: true, waste: true)
            if attempt(step, next, depth: depth) { return true }
        }
        return false
    }

    private func rankOfSlot(_ index: Int) -> Int { cardRank(slotRanks[index]) }
}

// MARK: - 트라이픽스

private final class TriPeaksSolver {
    private struct State: Hashable {
        var mask: UInt32
        var stockIndex: Int
        var waste: UInt8
    }

    private let seed: UInt64
    private let nodeLimit: Int
    private let recordSteps: Bool
    private var nodes = 0
    private var visited: Set<State> = []
    private var bestDepth = 0
    private var stock: [UInt8] = []
    private var steps: [SolverStep.Kind] = []

    init(seed: UInt64, nodeLimit: Int, recordSteps: Bool = false) {
        self.seed = seed
        self.nodeLimit = nodeLimit
        self.recordSteps = recordSteps
    }

    func run() -> SearchResult {
        let deck = Deck.shuffled(Deck.make(), seed: seed)
        // cardRank()는 0…51 코드를 기대하므로 슬롯은 카드 코드로 저장한다.
        // 스톡·웨이스트는 랭크(1…13)로 다루므로 여기서는 원값을 유지한다.
        slotRanks = Array(deck[0..<TriPeaks.slotCount]).map(cardCode)
        var mask: UInt32 = 0
        for i in 0..<TriPeaks.slotCount { mask |= (1 << UInt32(i)) }
        stock = Array(deck[(TriPeaks.slotCount + 1)...].reversed())
            .map { UInt8($0.rank.rawValue) }
        let initial = State(mask: mask, stockIndex: 0,
                            waste: UInt8(deck[TriPeaks.slotCount].rank.rawValue))
        visited.reserveCapacity(min(nodeLimit, 120_000))
        let solved = dfs(initial, depth: 0)
        let recorded = recordSteps ? steps.map(SolverStep.init) : []
        return SearchResult(solved: solved, nodes: nodes, depth: bestDepth,
                            steps: recorded)
    }

    private func attempt(_ step: SolverStep.Kind, _ next: State, depth: Int) -> Bool {
        steps.append(step)
        if dfs(next, depth: depth + 1) { return true }
        steps.removeLast()
        return false
    }

    private func dfs(_ state: State, depth: Int) -> Bool {
        if state.mask == 0 {
            bestDepth = max(bestDepth, depth)
            return true
        }
        nodes += 1
        if nodes > nodeLimit { return false }
        if !visited.insert(state).inserted { return false }
        if depth > bestDepth { bestDepth = depth }

        let slots = availableSlots(state.mask).filter {
            TriPeaks.adjacent(Rank(rawValue: cardRank(slotRanks[$0]))!,
                              Rank(rawValue: Int(state.waste))!)
        }
        // 더 많은 카드를 드러내는 수를 먼저.
        let ordered = slots.sorted { revealCount($0, mask: state.mask)
            > revealCount($1, mask: state.mask) }
        for slot in ordered {
            var next = state
            next.mask &= ~(1 << UInt32(slot))
            next.waste = UInt8(cardRank(slotRanks[slot]))
            if attempt(.peakToWaste(slot: slot), next, depth: depth) { return true }
        }

        if state.stockIndex < stock.count {
            var next = state
            next.waste = stock[state.stockIndex]
            next.stockIndex += 1
            if attempt(.draw, next, depth: depth) { return true }
        }
        return false
    }

    private var slotRanks: [UInt8] = []

    private func availableSlots(_ mask: UInt32) -> [Int] {
        (0..<TriPeaks.slotCount).filter { i in
            guard mask & (1 << UInt32(i)) != 0 else { return false }
            return TriPeaks.children(of: i).allSatisfy {
                mask & (1 << UInt32($0)) == 0
            }
        }
    }

    private func revealCount(_ index: Int, mask: UInt32) -> Int {
        let row = TriPeaks.row(of: index)
        guard row > 0 else { return 2 }
        let cx = TriPeaks.x(of: index)
        let prevStart = TriPeaks.rowStarts[row - 1]
        let prevCount = TriPeaks.rowCounts[row - 1]
        var count = 0
        for i in 0..<prevCount where abs(TriPeaks.rowXs[row - 1][i] - cx) == 0.5 {
            let parent = prevStart + i
            if TriPeaks.children(of: parent).allSatisfy({
                $0 == index || mask & (1 << UInt32($0)) == 0
            }) {
                count += 1
            }
        }
        return count
    }
}

// MARK: - 프리셀

private final class FreeCellSolver {
    private struct State: Hashable {
        var columns: [[UInt8]]
        var cells: [UInt8]      // 255 = 빈 칸
        var foundations: [UInt8] // 무늬별 0…13
    }

    private let seed: UInt64
    private let nodeLimit: Int
    private let recordSteps: Bool
    private var nodes = 0
    private var visited: Set<State> = []
    private var bestDepth = 0
    private let empty: UInt8 = 255
    /// `recordSteps`일 때만 채운다. 상태 → (부모 상태, 그 상태로 온 수들).
    /// `autoplaySafe`가 강제로 올린 카드도 함께 담는다.
    private var parents: [State: (parent: State, steps: [SolverStep.Kind])] = [:]
    /// 그리디 계열이 찾은 승리 경로.
    private var solutionSteps: [SolverStep.Kind] = []

    init(seed: UInt64, nodeLimit: Int, recordSteps: Bool = false) {
        self.seed = seed
        self.nodeLimit = nodeLimit
        self.recordSteps = recordSteps
    }

    func run() -> SearchResult {
        let deck = Deck.shuffled(Deck.make(), seed: seed).map(cardCode)
        var columns = Array(repeating: [UInt8](), count: 8)
        for (i, card) in deck.enumerated() {
            columns[i % 8].append(card)
        }
        let initial = State(columns: columns,
                            cells: Array(repeating: empty, count: 4),
                            foundations: Array(repeating: 0, count: 4))
        // 빠른 그리디 플레이아웃을 먼저 시도한다. 승리 한 줄만 찾으면 된다.
        if greedy(initial, restarts: 160) {
            return SearchResult(solved: true, nodes: nodes, depth: bestDepth,
                                steps: recordSteps ? solutionSteps.map(SolverStep.init) : [])
        }
        if greedyLookahead(initial, restarts: 60) {
            return SearchResult(solved: true, nodes: nodes, depth: bestDepth,
                                steps: recordSteps ? solutionSteps.map(SolverStep.init) : [])
        }
        if bestFirst(initial) {
            return SearchResult(solved: true, nodes: nodes, depth: bestDepth,
                                steps: recordSteps ? solutionSteps.map(SolverStep.init) : [])
        }
        visited.reserveCapacity(min(nodeLimit, 120_000))
        var steps: [SolverStep.Kind] = []
        let solved = dfs(initial, depth: 0, steps: &steps)
        return SearchResult(solved: solved, nodes: nodes, depth: bestDepth,
                            steps: recordSteps ? steps.map(SolverStep.init) : [])
    }

    private func bestFirst(_ initial: State) -> Bool {
        var start = initial
        let forced = autoplaySafe(&start)
        if recordSteps { parents[start] = (initial, forced) }
        var heap = MaxHeap<State>()
        var seen: Set<State> = [start]
        heap.push(start, score: evaluate(start))
        var expanded = 0
        while !heap.isEmpty {
            guard let state = heap.pop() else { break }
            expanded += 1
            nodes += 1
            if expanded > nodeLimit { return false }
            if isWon(state) {
                bestDepth = max(bestDepth, expanded)
                solutionSteps = path(to: state, from: initial)
                return true
            }
            for move in candidateMoves(state) {
                var next = state
                apply(move.step, to: &next)
                let extra = autoplaySafe(&next)
                let taken = [move.step] + extra
                if isWon(next) {
                    bestDepth = max(bestDepth, expanded)
                    if recordSteps { parents[next] = (state, taken) }
                    solutionSteps = path(to: next, from: initial)
                    return true
                }
                if seen.insert(next).inserted {
                    if recordSteps { parents[next] = (state, taken) }
                    heap.push(next, score: evaluate(next))
                }
            }
        }
        return false
    }

    /// 부모 사슬을 따라 승리 상태에서 초기 상태까지 거슬러 올라간다.
    private func path(to goal: State, from initial: State) -> [SolverStep.Kind] {
        guard recordSteps else { return [] }
        var chunks: [[SolverStep.Kind]] = []
        var cursor = goal
        while cursor != initial {
            guard let entry = parents[cursor] else { return [] }
            chunks.append(entry.steps)
            cursor = entry.parent
        }
        var result: [SolverStep.Kind] = []
        for chunk in chunks.reversed() { result.append(contentsOf: chunk) }
        return result
    }

    private func greedyLookahead(_ initial: State, restarts: Int) -> Bool {
        for restart in 0..<restarts {
            var state = initial
            var history: [SolverStep.Kind] = []
            var rng = SeededRandom(seed: seed &+ UInt64(restart &* 104729))
            for _ in 0..<280 {
                let forced = autoplaySafe(&state)
                if recordSteps { history.append(contentsOf: forced) }
                if isWon(state) {
                    bestDepth = max(bestDepth, restart)
                    if recordSteps { solutionSteps = history }
                    return true
                }
                let moves = candidateMoves(state)
                guard !moves.isEmpty else { break }
                var bestScore = Int.min
                var best: [Int] = []
                for (index, move) in moves.enumerated() {
                    var next = state
                    apply(move.step, to: &next)
                    autoplaySafe(&next)
                    let score = evaluate(next)
                    if score > bestScore {
                        bestScore = score
                        best = [index]
                    } else if score == bestScore {
                        best.append(index)
                    }
                }
                guard let chosen = best.randomElement(using: &rng) else { break }
                apply(moves[chosen].step, to: &state)
                if recordSteps { history.append(moves[chosen].step) }
                nodes += 1
            }
        }
        return false
    }

    private func evaluate(_ state: State) -> Int {
        var score = state.foundations.reduce(0) { $0 + Int($1) } * 1000
        score += emptyColumns(state) * 150
        score += emptyCells(state) * 30
        for c in state.cells where c != empty { score -= 35 }
        for column in state.columns {
            guard column.count > 1 else { continue }
            for i in 0..<(column.count - 1) {
                let lower = column[i]
                let upper = column[i + 1]
                if cardRank(lower) == cardRank(upper) + 1,
                   cardIsRed(lower) != cardIsRed(upper) {
                    score += 4
                } else {
                    score -= 12
                }
            }
            for (i, card) in column.enumerated() where cardRank(card) <= 2 {
                if i < column.count - 1 {
                    score -= 10 * (column.count - 1 - i)
                }
            }
        }
        return score
    }

    private func greedy(_ initial: State, restarts: Int) -> Bool {
        for restart in 0..<restarts {
            var state = initial
            var seen: Set<State> = [state]
            var history: [SolverStep.Kind] = []
            var rng = SeededRandom(seed: seed &+ UInt64(restart &* 7919))
            for _ in 0..<320 {
                let forced = autoplaySafe(&state)
                if recordSteps { history.append(contentsOf: forced) }
                if isWon(state) {
                    bestDepth = max(bestDepth, restart)
                    if recordSteps { solutionSteps = history }
                    return true
                }
                let moves = candidateMoves(state)
                guard !moves.isEmpty else { break }
                let limit = min(3, moves.count)
                let pick: Int
                if limit == 1 {
                    pick = 0
                } else {
                    let roll = Int(rng.next() % 100)
                    pick = roll < 70 ? 0 : (roll < 92 ? 1 : min(2, limit - 1))
                }
                var next = state
                var taken: [SolverStep.Kind] = []
                var applied = false
                for attempt in 0..<moves.count {
                    let index = (pick + attempt) % moves.count
                    var candidate = state
                    apply(moves[index].step, to: &candidate)
                    let extra = autoplaySafe(&candidate)
                    if seen.insert(candidate).inserted {
                        next = candidate
                        taken = [moves[index].step] + extra
                        applied = true
                        break
                    }
                }
                guard applied else { break }
                state = next
                if recordSteps { history.append(contentsOf: taken) }
                nodes += 1
            }
        }
        return false
    }

    private func isWon(_ state: State) -> Bool {
        state.foundations.allSatisfy { $0 == 13 }
    }

    private func emptyCells(_ state: State) -> Int {
        state.cells.filter { $0 == empty }.count
    }

    private func emptyColumns(_ state: State) -> Int {
        state.columns.filter(\.isEmpty).count
    }

    private func capacity(_ state: State, to column: Int) -> Int {
        var columns = emptyColumns(state)
        if state.columns[column].isEmpty && columns > 0 { columns -= 1 }
        return (emptyCells(state) + 1) * (1 << min(columns, 10))
    }

    private func dfs(_ state: State, depth: Int,
                     steps: inout [SolverStep.Kind]) -> Bool {
        var state = state
        let forced = autoplaySafe(&state)
        let base = steps.count
        if recordSteps { steps.append(contentsOf: forced) }
        var solved = false
        defer {
            if !solved && steps.count > base {
                steps.removeLast(steps.count - base)
            }
        }
        if isWon(state) {
            bestDepth = max(bestDepth, depth)
            solved = true
            return true
        }
        nodes += 1
        if nodes > nodeLimit { return false }
        if depth > 320 { return false }
        if !visited.insert(state).inserted { return false }
        if depth > bestDepth { bestDepth = depth }

        let moves = candidateMoves(state)
        for move in moves {
            var next = state
            apply(move.step, to: &next)
            steps.append(move.step)
            if dfs(next, depth: depth + 1, steps: &steps) {
                solved = true
                return true
            }
            steps.removeLast()
        }
        return false
    }

    private func candidateMoves(_ state: State) -> [(score: Int, step: SolverStep.Kind)] {
        var moves: [(score: Int, step: SolverStep.Kind)] = []

        // 1) 파운데이션(안전하지 않은 카드도 후보에 넣는다).
        for c in 0..<8 {
            guard let top = state.columns[c].last else { continue }
            let suit = cardSuit(top)
            guard Int(state.foundations[suit]) + 1 == cardRank(top) else { continue }
            moves.append((120 + cardRank(top),
                          .columnToFoundation(column: c, foundation: suit)))
        }
        for i in 0..<4 where state.cells[i] != empty {
            let code = state.cells[i]
            let suit = cardSuit(code)
            guard Int(state.foundations[suit]) + 1 == cardRank(code) else { continue }
            moves.append((110 + cardRank(code),
                          .cellToFoundation(cell: i, foundation: suit)))
        }

        // 2) 열 → 열. 카드를 드러내거나 열을 비우는 수를 우선한다.
        for from in 0..<8 {
            let column = state.columns[from]
            guard !column.isEmpty else { continue }
            let maxRun = validRunLength(column)
            guard maxRun > 0 else { continue }
            for to in 0..<8 where to != from {
                let cap = capacity(state, to: to)
                let largest = min(maxRun, cap)
                guard largest > 0 else { continue }
                // 긴 런과 1장 이동만 본다. 중간 길이는 대부분 긴 런으로 대체된다.
                var lengths: [Int] = [largest]
                if largest > 2 { lengths.append(largest - 1) }
                if largest > 1 { lengths.append(1) }
                for k in lengths {
                    let first = column[column.count - k]
                    if state.columns[to].isEmpty {
                        if k == column.count { continue }
                    } else {
                        guard canPlace(first, on: state.columns[to]) else { continue }
                    }
                    let reveals = k < column.count
                    let empties = k == column.count
                    let sameSuit = state.columns[to].last.map {
                        cardSuit($0) == cardSuit(first)
                    } ?? false
                    let score = (reveals ? 300 : 0) + (empties ? 200 : 0)
                        + (sameSuit ? 60 : 0) + k
                    moves.append((score, .columnToColumn(from: from, count: k, to: to)))
                }
            }
        }

        // 3) 프리셀에 넣기. 카드를 드러내는 경우만.
        for c in 0..<8 {
            guard !state.columns[c].isEmpty else { continue }
            if let slot = state.cells.firstIndex(where: { $0 == empty }) {
                let score = state.columns[c].count > 1 ? 40 : 10
                moves.append((score, .columnToCell(column: c, cell: slot)))
            }
        }

        // 4) 프리셀 → 열.
        for i in 0..<4 where state.cells[i] != empty {
            let code = state.cells[i]
            for c in 0..<8 {
                guard canPlace(code, on: state.columns[c]) else { continue }
                let sameSuit = state.columns[c].last.map {
                    cardSuit($0) == cardSuit(code)
                } ?? false
                moves.append((sameSuit ? 80 : 30, .cellToColumn(cell: i, column: c)))
            }
        }
        moves.sort { $0.score > $1.score }
        return moves
    }

    /// 솔버 상태에 한 수를 적용한다. 실제 엔진과 같은 규칙을 따른다.
    private func apply(_ step: SolverStep.Kind, to state: inout State) {
        switch step {
        case .columnToFoundation(let column, let foundation):
            state.columns[column].removeLast()
            state.foundations[foundation] += 1
        case .cellToFoundation(let cell, let foundation):
            state.cells[cell] = empty
            state.foundations[foundation] += 1
        case .columnToColumn(let from, let count, let to):
            let run = Array(state.columns[from].suffix(count))
            state.columns[from].removeLast(count)
            state.columns[to].append(contentsOf: run)
        case .columnToCell(let column, let cell):
            state.cells[cell] = state.columns[column].removeLast()
        case .cellToColumn(let cell, let column):
            let code = state.cells[cell]
            state.cells[cell] = empty
            state.columns[column].append(code)
        default:
            break
        }
    }

    /// 안전한 파운데이션 이동은 강제로 처리해 탐색 폭을 줄인다.
    /// 경로를 기록할 때를 위해 실제로 올린 카드를 돌려준다.
    @discardableResult
    private func autoplaySafe(_ state: inout State) -> [SolverStep.Kind] {
        var steps: [SolverStep.Kind] = []
        var changed = true
        while changed {
            changed = false
            for c in 0..<8 {
                guard let top = state.columns[c].last else { continue }
                let suit = cardSuit(top)
                let rank = cardRank(top)
                guard Int(state.foundations[suit]) + 1 == rank,
                      isSafeToFoundation(top, state: state) else { continue }
                state.columns[c].removeLast()
                state.foundations[suit] += 1
                steps.append(.columnToFoundation(column: c, foundation: suit))
                changed = true
            }
            for i in 0..<4 where state.cells[i] != empty {
                let code = state.cells[i]
                let suit = cardSuit(code)
                let rank = cardRank(code)
                guard Int(state.foundations[suit]) + 1 == rank,
                      isSafeToFoundation(code, state: state) else { continue }
                state.cells[i] = empty
                state.foundations[suit] += 1
                steps.append(.cellToFoundation(cell: i, foundation: suit))
                changed = true
            }
        }
        return steps
    }

    private func isSafeToFoundation(_ code: UInt8, state: State) -> Bool {
        let rank = cardRank(code)
        if rank <= 2 { return true }
        let suit = cardSuit(code)
        let opposites = (0..<4).filter { $0 != suit && cardIsRed(UInt8($0 * 13)) != cardIsRed(code) }
        return opposites.allSatisfy { Int(state.foundations[$0]) >= rank - 1 }
    }

    private func canPlace(_ code: UInt8, on column: [UInt8]) -> Bool {
        guard let top = column.last else { return true }
        return cardRank(top) == cardRank(code) + 1
            && cardIsRed(top) != cardIsRed(code)
    }

    private func validRunLength(_ column: [UInt8]) -> Int {
        guard !column.isEmpty else { return 0 }
        var length = 1
        var i = column.count - 2
        while i >= 0 {
            let lower = column[i]
            let upper = column[i + 1]
            guard cardRank(lower) == cardRank(upper) + 1,
                  cardIsRed(lower) != cardIsRed(upper) else { break }
            length += 1
            i -= 1
        }
        return length
    }
}

// MARK: - 클론다이크

private final class KlondikeSolver {
    private struct State: Hashable {
        var columns: [[UInt8]]
        var hidden: [UInt8]
        var stock: [UInt8]
        var waste: [UInt8]
        var foundations: [UInt8]
    }

    private let seed: UInt64
    private let drawCount: Int
    private let nodeLimit: Int
    /// 승리 경로를 뽑을지. 감사 기본 경로에서는 끄고, 재생 검증에서만 켠다.
    private let recordSteps: Bool
    /// 우선순위에서 수 한 개당 깎는 점수. 0이면 기존(파운데이션 우선) 그대로.
    private let depthPenalty: Int
    private var nodes = 0
    private var visited: Set<State> = []
    private var bestDepth = 0
    /// `recordSteps`일 때만 채운다. 상태 → (부모 상태, 그 상태로 온 수).
    private var parents: [State: (parent: State, step: SolverStep.Kind)] = [:]

    init(seed: UInt64, options: GameOptions, nodeLimit: Int,
         recordSteps: Bool = false, depthPenalty: Int = 0) {
        self.seed = seed
        self.drawCount = options.klondikeDraw == 3 ? 3 : 1
        self.nodeLimit = nodeLimit
        self.recordSteps = recordSteps
        self.depthPenalty = depthPenalty
    }

    func run() -> SearchResult {
        let deck = Deck.shuffled(Deck.make(), seed: seed).map(cardCode)
        var columns = Array(repeating: [UInt8](), count: 7)
        var hidden = Array(repeating: UInt8(0), count: 7)
        var index = 0
        for column in 0..<7 {
            for row in 0...column {
                columns[column].append(deck[index])
                index += 1
                if row < column { hidden[column] += 1 }
            }
        }
        let stock = Array(deck[index...])
        let initial = State(columns: columns, hidden: hidden, stock: stock,
                            waste: [], foundations: Array(repeating: 0, count: 4))
        if let steps = bestFirst(initial) {
            return SearchResult(solved: true, nodes: nodes, depth: bestDepth,
                                steps: steps)
        }
        visited.reserveCapacity(min(nodeLimit, 120_000))
        var steps: [SolverStep.Kind] = []
        let solved = dfs(initial, depth: 0, steps: &steps)
        return SearchResult(solved: solved, nodes: nodes, depth: bestDepth,
                            steps: solved ? steps.map(SolverStep.init) : [])
    }

    /// 성공하면 승리 경로(기록을 켠 경우)를, 실패하면 nil을 돌려준다.
    private func bestFirst(_ initial: State) -> [SolverStep]? {
        var heap = MaxHeap<(state: State, depth: Int)>()
        var seen: Set<State> = [initial]
        heap.push((initial, 0), score: evaluate(initial))
        var expanded = 0
        while !heap.isEmpty {
            guard let (state, depth) = heap.pop() else { break }
            expanded += 1
            nodes += 1
            if expanded > nodeLimit { return nil }
            if isWon(state) {
                bestDepth = max(bestDepth, expanded)
                return path(to: state, from: initial)
            }
            for (_, step) in candidateMoves(state) {
                var next = state
                apply(step, to: &next)
                guard seen.insert(next).inserted else { continue }
                if recordSteps { parents[next] = (state, step) }
                if isWon(next) {
                    bestDepth = max(bestDepth, expanded)
                    return path(to: next, from: initial)
                }
                let nextDepth = depth + 1
                heap.push((next, nextDepth),
                          score: evaluate(next) - depthPenalty * nextDepth)
            }
        }
        return nil
    }

    /// 부모 사슬을 따라 승리 상태에서 초기 상태까지 거슬러 올라간다.
    private func path(to goal: State, from initial: State) -> [SolverStep] {
        guard recordSteps else { return [] }
        var steps: [SolverStep] = []
        var cursor = goal
        while cursor != initial {
            guard let entry = parents[cursor] else { return [] }
            steps.append(SolverStep(entry.step))
            cursor = entry.parent
        }
        return steps.reversed()
    }

    private func evaluate(_ state: State) -> Int {
        var score = state.foundations.reduce(0) { $0 + Int($1) } * 10_000
        let hiddenTotal = state.hidden.reduce(0) { $0 + Int($1) }
        score -= hiddenTotal * 900
        score += state.columns.filter(\.isEmpty).count * 200
        for column in state.columns {
            guard column.count > 1 else { continue }
            for i in 0..<(column.count - 1) {
                let lower = column[i]
                let upper = column[i + 1]
                if cardRank(lower) == cardRank(upper) + 1,
                   cardIsRed(lower) != cardIsRed(upper) {
                    score += 6
                }
            }
        }
        if state.waste.isEmpty { score += 20 }
        return score
    }

    private func isWon(_ state: State) -> Bool {
        state.foundations.allSatisfy { $0 == 13 }
    }

    private func faceUpCount(_ state: State, _ column: Int) -> Int {
        max(0, state.columns[column].count - Int(state.hidden[column]))
    }

    private func dfs(_ state: State, depth: Int,
                     steps: inout [SolverStep.Kind]) -> Bool {
        if isWon(state) {
            bestDepth = max(bestDepth, depth)
            return true
        }
        nodes += 1
        if nodes > nodeLimit { return false }
        if depth > 420 { return false }
        if !visited.insert(state).inserted { return false }
        if depth > bestDepth { bestDepth = depth }

        for move in candidateMoves(state) {
            var next = state
            apply(move.step, to: &next)
            steps.append(move.step)
            if dfs(next, depth: depth + 1, steps: &steps) { return true }
            steps.removeLast()
        }
        return false
    }

    /// 솔버 상태에 한 수를 적용한다. 실제 엔진과 같은 규칙을 따른다.
    private func apply(_ step: SolverStep.Kind, to state: inout State) {
        switch step {
        case .draw:
            let take = min(drawCount, state.stock.count)
            let drawn = Array(state.stock.suffix(take))
            state.stock.removeLast(take)
            state.waste.append(contentsOf: drawn)
        case .recycle:
            state.stock = state.waste.reversed()
            state.waste = []
        case .wasteToFoundation(let foundation):
            state.waste.removeLast()
            state.foundations[foundation] += 1
        case .wasteToColumn(let column):
            state.columns[column].append(state.waste.removeLast())
        case .columnToFoundation(let column, let foundation):
            state.columns[column].removeLast()
            state.foundations[foundation] += 1
        case .columnToColumn(let from, let count, let to):
            let run = Array(state.columns[from].suffix(count))
            state.columns[from].removeLast(count)
            state.columns[to].append(contentsOf: run)
            flipIfNeeded(&state, column: from)
        default:
            // 클론다이크는 나머지 게임 전용 수를 만들지 않는다.
            break
        }
    }

    private func candidateMoves(_ state: State) -> [(score: Int, step: SolverStep.Kind)] {
        var moves: [(score: Int, step: SolverStep.Kind)] = []

        // 1) 파운데이션.
        for c in 0..<7 {
            guard let top = state.columns[c].last else { continue }
            let suit = cardSuit(top)
            guard Int(state.foundations[suit]) + 1 == cardRank(top) else { continue }
            moves.append((1000, .columnToFoundation(column: c, foundation: suit)))
        }
        if let top = state.waste.last {
            let suit = cardSuit(top)
            if Int(state.foundations[suit]) + 1 == cardRank(top) {
                moves.append((990, .wasteToFoundation(foundation: suit)))
            }
        }

        // 2) 웨이스트 → 열.
        if let top = state.waste.last {
            for c in 0..<7 {
                guard canPlace(top, on: state.columns[c]) else { continue }
                let score = state.columns[c].isEmpty ? 250 : 300
                moves.append((score, .wasteToColumn(column: c)))
            }
        }

        // 3) 열 → 열. 뒤집힌 카드가 드러나는 수를 우선.
        for from in 0..<7 {
            let visible = faceUpCount(state, from)
            guard visible > 0 else { continue }
            let start = state.columns[from].count - visible
            let runLengths = validRunLengths(state.columns[from], start: start)
            for (k, runFirst) in runLengths {
                for to in 0..<7 where to != from {
                    if state.columns[to].isEmpty {
                        guard cardRank(runFirst) == 13 else { continue }
                    } else {
                        guard let top = state.columns[to].last,
                              cardRank(top) == cardRank(runFirst) + 1,
                              cardIsRed(top) != cardIsRed(runFirst) else { continue }
                    }
                    let reveal = state.hidden[from] > 0 && k == visible
                    let empty = state.columns[to].isEmpty
                    let score = (reveal ? 600 : 0) + (empty ? 100 : 0) + k
                    moves.append((score, .columnToColumn(from: from, count: k, to: to)))
                }
            }
        }

        // 4) 스톡.
        if !state.stock.isEmpty {
            moves.append((30, .draw))
        } else if !state.waste.isEmpty {
            moves.append((20, .recycle))
        }
        moves.sort { $0.score > $1.score }
        return moves
    }

    private func flipIfNeeded(_ state: inout State, column: Int) {
        let remaining = state.columns[column].count
        guard state.hidden[column] > 0, remaining == Int(state.hidden[column]) else {
            return
        }
        state.hidden[column] -= 1
    }

    /// (이동할 카드 수, 런의 첫 카드) 목록. start는 앞면 구간의 시작.
    private func validRunLengths(_ column: [UInt8], start: Int) -> [(Int, UInt8)] {
        guard start < column.count else { return [] }
        var result: [(Int, UInt8)] = []
        for k in 1...(column.count - start) {
            let first = column[column.count - k]
            var valid = true
            if k > 1 {
                for offset in 1..<k {
                    let lower = column[column.count - k + offset - 1]
                    let upper = column[column.count - k + offset]
                    if cardRank(lower) != cardRank(upper) + 1
                        || cardIsRed(lower) == cardIsRed(upper) {
                        valid = false
                        break
                    }
                }
            }
            if valid { result.append((k, first)) }
        }
        return result
    }

    private func canPlace(_ code: UInt8, on column: [UInt8]) -> Bool {
        guard let top = column.last else { return cardRank(code) == 13 }
        return cardRank(top) == cardRank(code) + 1
            && cardIsRed(top) != cardIsRed(code)
    }
}

// MARK: - 스파이더

private final class SpiderSolver {
    private struct State: Hashable {
        var columns: [[UInt8]]
        var hidden: [UInt8]
        var stockRemaining: Int
        var completed: UInt8
    }

    private let seed: UInt64
    private let suits: Int
    private let nodeLimit: Int
    private let recordSteps: Bool
    private var nodes = 0
    private var visited: Set<State> = []
    private var bestDepth = 0
    private var stock: [UInt8] = []
    /// `recordSteps`일 때만 채운다. 상태 → (부모 상태, 그 상태로 온 수).
    private var parents: [State: (parent: State, steps: [SolverStep.Kind])] = [:]
    /// 그리디 계열이 찾은 승리 경로.
    private var solutionSteps: [SolverStep.Kind] = []

    init(seed: UInt64, options: GameOptions, nodeLimit: Int,
         recordSteps: Bool = false) {
        self.seed = seed
        self.suits = options.spiderSuits
        self.nodeLimit = nodeLimit
        self.recordSteps = recordSteps
    }

    func run() -> SearchResult {
        let deck = Deck.shuffled(Deck.spider(suits: suits), seed: seed).map(cardCode)
        var columns = Array(repeating: [UInt8](), count: 10)
        var hidden = Array(repeating: UInt8(0), count: 10)
        var index = 0
        for column in 0..<10 {
            let count = column < 4 ? 6 : 5
            for row in 0..<count {
                columns[column].append(deck[index])
                index += 1
                if row < count - 1 { hidden[column] += 1 }
            }
        }
        stock = Array(deck[index...])
        var initial = State(columns: columns, hidden: hidden,
                            stockRemaining: stock.count, completed: 0)
        normalize(&initial)
        // 4무늬처럼 같은 무늬 런이 드문 판은 다양한 줄기를 유지하는 빔 탐색이 강하다.
        if suits >= 2 {
            let restarts = suits >= 4 ? max(1_200, nodeLimit / 120)
                                       : max(700, nodeLimit / 220)
            if greedy(initial, restarts: restarts) {
                return solvedResult()
            }
        } else if greedy(initial, restarts: 260) {
            return solvedResult()
        }
        if suits >= 2, beamSearch(initial, width: 200) {
            return solvedResult()
        }
        if suits >= 2, greedyLookahead(initial, restarts: 100) {
            return solvedResult()
        }
        if bestFirst(initial) {
            return solvedResult()
        }
        visited.reserveCapacity(min(nodeLimit, 120_000))
        var steps: [SolverStep.Kind] = []
        let solved = dfs(initial, depth: 0, steps: &steps)
        return SearchResult(solved: solved, nodes: nodes, depth: bestDepth,
                            steps: recordSteps ? steps.map(SolverStep.init) : [])
    }

    private func solvedResult() -> SearchResult {
        SearchResult(solved: true, nodes: nodes, depth: bestDepth,
                     steps: recordSteps ? solutionSteps.map(SolverStep.init) : [])
    }

    /// 폭 width의 빔을 유지하며 승리 상태를 찾는다. 중복 상태는 버린다.
    private func beamSearch(_ initial: State, width: Int) -> Bool {
        var beam: [State] = [initial]
        var seen: Set<State> = [initial]
        var layer = 0
        while !beam.isEmpty && layer < 240 {
            layer += 1
            var candidates: [(state: State, score: Int)] = []
            for state in beam {
                for move in candidateMoves(state) {
                    var next = state
                    apply(move.step, to: &next)
                    normalize(&next)
                    nodes += 1
                    if nodes > nodeLimit { return false }
                    if recordSteps { parents[next] = (state, [move.step]) }
                    if next.completed == 8 {
                        bestDepth = max(bestDepth, layer)
                        solutionSteps = path(to: next, from: initial)
                        return true
                    }
                    if seen.insert(next).inserted {
                        candidates.append((next, evaluate(next)))
                    }
                }
            }
            guard !candidates.isEmpty else { return false }
            candidates.sort { $0.score > $1.score }
            beam = candidates.prefix(width).map(\.state)
        }
        return false
    }

    /// 부모 사슬을 따라 승리 상태에서 초기 상태까지 거슬러 올라간다.
    private func path(to goal: State, from initial: State) -> [SolverStep.Kind] {
        guard recordSteps else { return [] }
        var chunks: [[SolverStep.Kind]] = []
        var cursor = goal
        while cursor != initial {
            guard let entry = parents[cursor] else { return [] }
            chunks.append(entry.steps)
            cursor = entry.parent
        }
        var result: [SolverStep.Kind] = []
        for chunk in chunks.reversed() { result.append(contentsOf: chunk) }
        return result
    }

    private func greedyLookahead(_ initial: State, restarts: Int) -> Bool {
        for restart in 0..<restarts {
            var state = initial
            var history: [SolverStep.Kind] = []
            var rng = SeededRandom(seed: seed &+ UInt64(restart &* 99991))
            for _ in 0..<280 {
                if state.completed == 8 {
                    bestDepth = max(bestDepth, restart)
                    if recordSteps { solutionSteps = history }
                    return true
                }
                let moves = candidateMoves(state)
                guard !moves.isEmpty else { break }
                var scored: [(score: Int, index: Int)] = []
                for (index, move) in moves.enumerated() {
                    var next = state
                    apply(move.step, to: &next)
                    normalize(&next)
                    nodes += 1
                    if nodes > nodeLimit { return false }
                    scored.append((evaluate(next), index))
                }
                scored.sort { $0.score > $1.score }
                let top = min(3, scored.count)
                let pick = top == 1 ? 0 : Int(rng.next() % UInt64(top))
                apply(moves[scored[pick].index].step, to: &state)
                normalize(&state)
                if recordSteps { history.append(moves[scored[pick].index].step) }
            }
        }
        return false
    }

    private struct Weights {
        var hidden = 1_500
        var sameSuit = 150
        var mixed = 10
        var longest = 40
        var pure = 260
        var empty = 250
        var reveal = 800
        var breakPenalty = 120
        var clear = 180
        var stock = 250
        var single = 40

        /// 재시작마다 다른 휴리스틱을 시도한다. 4무늬처럼 한 가지 평가로는
        /// 잘못된 줄기에 갇히는 판을 여러 관점으로 탐색하기 위해서다.
        static func random(_ rng: inout SeededRandom) -> Weights {
            func pick(_ low: Int, _ high: Int) -> Int {
                low + Int(rng.next() % UInt64(max(1, high - low + 1)))
            }
            return Weights(hidden: pick(800, 3_200),
                           sameSuit: pick(120, 900),
                           mixed: pick(0, 30),
                           longest: pick(15, 90),
                           pure: pick(80, 420),
                           empty: pick(80, 420),
                           reveal: pick(400, 1_400),
                           breakPenalty: pick(40, 600),
                           clear: pick(40, 360),
                           stock: pick(80, 500),
                           single: pick(10, 90))
        }
    }

    private func greedy(_ initial: State, restarts: Int) -> Bool {
        for restart in 0..<restarts {
            var state = initial
            var seen: Set<State> = [state]
            var history: [SolverStep.Kind] = []
            var rng = SeededRandom(seed: seed &+ UInt64(restart &* 15485863))
            let weights = Weights.random(&rng)
            for _ in 0..<420 {
                if state.completed == 8 {
                    bestDepth = max(bestDepth, restart)
                    if recordSteps { solutionSteps = history }
                    return true
                }
                let moves = candidateMoves(state, weights: weights)
                guard !moves.isEmpty else { break }
                let limit = min(3, moves.count)
                var pick: Int
                if limit == 1 {
                    pick = 0
                } else {
                    let roll = Int(rng.next() % 100)
                    pick = roll < 55 ? 0 : (roll < 80 ? min(1, limit - 1)
                                        : (roll < 92 ? min(2, limit - 1)
                                        : Int(rng.next() % UInt64(moves.count))))
                }
                var next = state
                var taken: SolverStep.Kind?
                var applied = false
                for attempt in 0..<moves.count {
                    let index = (pick + attempt) % moves.count
                    var candidate = state
                    apply(moves[index].step, to: &candidate)
                    normalize(&candidate)
                    if seen.insert(candidate).inserted {
                        next = candidate
                        taken = moves[index].step
                        applied = true
                        break
                    }
                }
                guard applied else { break }
                state = next
                if recordSteps, let taken { history.append(taken) }
                nodes += 1
            }
        }
        return false
    }

    private func bestFirst(_ initial: State) -> Bool {
        var heap = MaxHeap<State>()
        var seen: Set<State> = [initial]
        heap.push(initial, score: evaluate(initial))
        var expanded = 0
        while !heap.isEmpty {
            guard let state = heap.pop() else { break }
            expanded += 1
            nodes += 1
            if expanded > nodeLimit { return false }
            if state.completed == 8 {
                bestDepth = max(bestDepth, expanded)
                solutionSteps = path(to: state, from: initial)
                return true
            }
            for move in candidateMoves(state) {
                var next = state
                apply(move.step, to: &next)
                normalize(&next)
                if recordSteps { parents[next] = (state, [move.step]) }
                if next.completed == 8 {
                    bestDepth = max(bestDepth, expanded)
                    solutionSteps = path(to: next, from: initial)
                    return true
                }
                if seen.insert(next).inserted {
                    heap.push(next, score: evaluate(next))
                }
            }
        }
        return false
    }

    private func evaluate(_ state: State) -> Int {
        var score = Int(state.completed) * 1_000_000
        let hiddenTotal = state.hidden.reduce(0) { $0 + Int($1) }
        score -= hiddenTotal * 1_500
        for column in state.columns where !column.isEmpty {
            if column.count == 1 { score += 40; continue }
            var longest = 1
            var run = 1
            var suitMask = 1 << cardSuit(column[0])
            for i in 1..<column.count {
                let lower = column[i - 1]
                let upper = column[i]
                suitMask |= 1 << cardSuit(upper)
                if cardRank(lower) == cardRank(upper) + 1 {
                    if cardSuit(lower) == cardSuit(upper) {
                        score += 150
                        run += 1
                        longest = max(longest, run)
                    } else {
                        score += 10
                        run = 1
                    }
                } else {
                    run = 1
                }
            }
            score += longest * longest * 40
            if suitMask.nonzeroBitCount == 1 { score += 260 }
        }
        score += state.columns.filter(\.isEmpty).count * 250
        return score
    }

    private func dfs(_ state: State, depth: Int,
                     steps: inout [SolverStep.Kind]) -> Bool {
        if state.completed == 8 {
            bestDepth = max(bestDepth, depth)
            return true
        }
        nodes += 1
        if nodes > nodeLimit { return false }
        if depth > 420 { return false }
        if !visited.insert(state).inserted { return false }
        if depth > bestDepth { bestDepth = depth }

        for move in candidateMoves(state) {
            var next = state
            apply(move.step, to: &next)
            normalize(&next)
            steps.append(move.step)
            if dfs(next, depth: depth + 1, steps: &steps) { return true }
            steps.removeLast()
        }
        return false
    }

    private func candidateMoves(_ state: State,
                                weights: Weights = Weights()) -> [(score: Int, step: SolverStep.Kind)] {
        var moves: [(score: Int, step: SolverStep.Kind)] = []
        for from in 0..<10 {
            let visible = faceUpCount(state, from)
            guard visible > 0 else { continue }
            for k in 1...visible {
                let first = state.columns[from][state.columns[from].count - k]
                guard validSpiderRun(state.columns[from], k: k) else { continue }
                for to in 0..<10 where to != from {
                    if state.columns[to].isEmpty {
                        if k == state.columns[from].count { continue }
                    } else {
                        guard let top = state.columns[to].last,
                              cardRank(top) == cardRank(first) + 1 else { continue }
                    }
                    let reveal = state.hidden[from] > 0 && k == visible
                    let sameSuit = state.columns[to].last.map {
                        cardSuit($0) == cardSuit(first)
                    } ?? false
                    let clears = k == state.columns[from].count
                    // 이미 만들어진 같은 무늬 연결을 끊는 수는 되도록 미룬다.
                    // 긴 런을 끊을수록 감점을 크게 해서 4무늬에서도 런이 유지되게 한다.
                    var breakPenalty = 0
                    if k < state.columns[from].count {
                        let belowIndex = state.columns[from].count - k - 1
                        let below = state.columns[from][belowIndex]
                        if cardSuit(below) == cardSuit(first),
                           cardRank(below) == cardRank(first) + 1 {
                            var runLength = 2
                            var i = belowIndex - 1
                            while i >= 0 {
                                let lower = state.columns[from][i]
                                let upper = state.columns[from][i + 1]
                                if cardSuit(lower) == cardSuit(upper),
                                   cardRank(lower) == cardRank(upper) + 1 {
                                    runLength += 1
                                    i -= 1
                                } else {
                                    break
                                }
                            }
                            breakPenalty = weights.breakPenalty * runLength
                        }
                    }
                    let score = (reveal ? weights.reveal : 0)
                        + (sameSuit ? weights.sameSuit : 0)
                        + (state.columns[to].isEmpty ? weights.empty : 0)
                        + (clears ? weights.clear : 0) + k - breakPenalty
                    moves.append((score, .columnToColumn(from: from, count: k, to: to)))
                }
            }
        }
        if state.stockRemaining >= 10 && state.columns.allSatisfy({ !$0.isEmpty }) {
            moves.append((weights.stock, .stockDeal))
        }
        moves.sort { $0.score > $1.score }
        return moves
    }

    /// 솔버 상태에 한 수를 적용한다. 실제 엔진과 같은 규칙을 따른다.
    private func apply(_ step: SolverStep.Kind, to state: inout State) {
        switch step {
        case .columnToColumn(let from, let count, let to):
            let run = Array(state.columns[from].suffix(count))
            state.columns[from].removeLast(count)
            state.columns[to].append(contentsOf: run)
            flipIfNeeded(&state, column: from)
        case .stockDeal:
            let start = state.stockRemaining - 10
            for i in 0..<10 {
                state.columns[i].append(stock[start + i])
            }
            state.stockRemaining -= 10
        default:
            // 스파이더는 나머지 게임 전용 수를 만들지 않는다.
            break
        }
    }

    private func faceUpCount(_ state: State, _ column: Int) -> Int {
        max(0, state.columns[column].count - Int(state.hidden[column]))
    }

    private func flipIfNeeded(_ state: inout State, column: Int) {
        let remaining = state.columns[column].count
        guard state.hidden[column] > 0, remaining == Int(state.hidden[column]) else {
            return
        }
        state.hidden[column] -= 1
    }

    private func validSpiderRun(_ column: [UInt8], k: Int) -> Bool {
        guard k <= column.count else { return false }
        guard k == 1 else {
            for offset in 1..<k {
                let lower = column[column.count - k + offset - 1]
                let upper = column[column.count - k + offset]
                if cardSuit(lower) != cardSuit(upper)
                    || cardRank(lower) != cardRank(upper) + 1 {
                    return false
                }
            }
            return true
        }
        return true
    }

    private func normalize(_ state: inout State) {
        var changed = true
        while changed {
            changed = false
            for column in 0..<10 {
                let cards = state.columns[column]
                guard cards.count >= 13 else { continue }
                let suffix = Array(cards.suffix(13))
                guard suffix[0] % 13 == 12 else { continue }
                let suit = cardSuit(suffix[0])
                var valid = true
                for offset in 0..<13 {
                    if cardSuit(suffix[offset]) != suit
                        || cardRank(suffix[offset]) != 13 - offset {
                        valid = false
                        break
                    }
                }
                guard valid else { continue }
                state.columns[column].removeLast(13)
                state.completed += 1
                if state.columns[column].count == Int(state.hidden[column]),
                   state.hidden[column] > 0 {
                    state.hidden[column] -= 1
                }
                changed = true
                if state.completed == 8 { return }
            }
        }
    }
}
