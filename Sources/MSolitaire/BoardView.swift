// BoardView.swift — 카드 판을 Canvas 하나로 그리고 입력(클릭·드래그)과 이동 애니메이션을 처리한다.

import SwiftUI
import QuartzCore
import MSolitaireKit

struct DragState {
    let pile: PileID
    let index: Int
    let cards: [Card]
    let rects: [CGRect]
    var translation: CGSize
}

struct MotionItem: Identifiable {
    enum Kind {
        case move
        case remove
    }

    let id: Int
    let card: Card
    let from: CGRect
    let to: CGRect
    let delay: Double
    let duration: Double
    let kind: Kind

    /// 레이아웃 변화로 생길 애니메이션 목록. 화면 없이 검사할 수 있도록 순수 함수로 둔다.
    /// - Parameters:
    ///   - origins: 드래그로 놓은 카드의 시작 좌표(있으면 이전 레이아웃 좌표 대신 쓴다).
    ///   - liveIDs: 아직 판에 남아 있는 카드. 화면에서 잠시 가려졌을 뿐인 카드를 지우지 않는다.
    static func plan(old: BoardLayout, new: BoardLayout, kind: GameKind,
                     origins: [Int: CGRect] = [:], liveIDs: Set<Int>) -> [MotionItem] {
        func isNearlyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5
                && abs(a.width - b.width) < 0.5 && abs(a.height - b.height) < 0.5
        }

        var oldByID: [Int: CardSpot] = [:]
        oldByID.reserveCapacity(old.cards.count)
        for spot in old.cards { oldByID[spot.card.id] = spot }
        let oldIDs = Set(oldByID.keys)
        let newIDs = Set(new.cards.map(\.card.id))

        var items: [MotionItem] = []
        var order = 0

        // 1) 양쪽에 있는 카드: 이전 위치 → 새 위치.
        for spot in new.cards {
            guard let previous = oldByID[spot.card.id] else { continue }
            let from = origins[spot.card.id] ?? previous.rect
            guard !isNearlyEqual(from, spot.rect) else { continue }
            let distance = hypot(spot.rect.midX - from.midX, spot.rect.midY - from.midY)
            let duration = min(0.24, max(0.14, 0.11 + Double(distance) / 2_400))
            items.append(MotionItem(id: spot.card.id, card: spot.card,
                                    from: from, to: spot.rect,
                                    delay: Double(order) * 0.008,
                                    duration: duration, kind: .move))
            order += 1
        }

        // 새 판(수십 장이 한꺼번에 이동)은 애니메이션하지 않는다.
        if order > 16 { return [] }

        // 2) 스톡에서 새로 나온 카드만 스톡 위치에서 시작한다.
        //    웨이스트 위 카드를 치워 드러난 카드는 이미 그 자리에 있던 카드이므로
        //    스톡에서 날아오면 안 된다. 드러난 카드의 더미 인덱스가 이전 맨 위보다
        //    작으면 새로 넘긴 카드가 아니라 가려져 있던 카드다.
        let oldWasteTop = old.cards.filter { $0.pile.kind == .waste }.map(\.index).max()
        let appeared = new.cards.filter {
            !oldIDs.contains($0.card.id) && $0.pile.kind != .stock
        }
        let fromStock = appeared.filter { spot in
            switch spot.pile.kind {
            case .waste:
                guard let top = oldWasteTop else { return true }
                return spot.index > top
            case .tableau:
                return kind == .spider
            default:
                return false
            }
        }
        if old.stockRect != .zero, appeared.count <= 12, fromStock.count == appeared.count {
            for (index, spot) in appeared.enumerated() {
                items.append(MotionItem(id: spot.card.id, card: spot.card,
                                        from: old.stockRect, to: spot.rect,
                                        delay: Double(index) * 0.020,
                                        duration: 0.18, kind: .move))
            }
        }

        // 3) 판에서 완전히 사라진 카드(짝 제거·세트 완성): 축소하며 페이드.
        //    스톡 재순환처럼 더미에 남아 있고 화면에서만 가려진 카드는 페이드하지 않는다.
        let removed = old.cards.filter {
            !newIDs.contains($0.card.id) && !liveIDs.contains($0.card.id)
        }
        if removed.count > 0, removed.count <= 13 {
            for (index, spot) in removed.enumerated() {
                items.append(MotionItem(id: spot.card.id, card: spot.card,
                                        from: spot.rect,
                                        to: spot.rect.insetBy(dx: 12, dy: 12),
                                        delay: Double(index) * 0.010,
                                        duration: 0.16, kind: .remove))
            }
        }
        return items
    }
}

private struct MotionState {
    let items: [MotionItem]
    let start: CFTimeInterval
    let total: Double
    var elapsed: Double = 0
}

struct BoardView: View {
    @ObservedObject var controller: GameController
    @Environment(\.displayScale) private var displayScale
    @State private var layout: BoardLayout
    @State private var backImage: CGImage?

    @State private var drag: DragState?
    @State private var lastTap: (key: String, time: Date)?
    @State private var motion: MotionState?
    @State private var motionTask: Task<Void, Never>?
    @State private var pendingOrigins: [Int: CGRect] = [:]

    init(controller: GameController) {
        self._controller = ObservedObject(wrappedValue: controller)
        self._layout = State(initialValue: BoardLayout.make(game: controller.game,
                                                            kind: controller.kind))
    }

    private var theme: TableTheme {
        tableThemes[controller.settings.table] ?? tableThemes["green"]!
    }

    private var back: BackTheme {
        backThemes[controller.settings.back] ?? backThemes["lattice"]!
    }

    /// 뒷면 비트맵을 다시 구워야 하는 조건. 테마나 화면 배율이 바뀔 때만 갱신한다.
    private var backKey: String {
        "\(controller.settings.back)|\(back.titleKey)|\(Int((displayScale * 100).rounded()))"
    }

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / BoardLayout.designWidth,
                            geo.size.height / BoardLayout.designHeight)
            let offset = CGPoint(x: (geo.size.width - BoardLayout.designWidth * scale) / 2,
                                 y: (geo.size.height - BoardLayout.designHeight * scale) / 2)

            ZStack {
                // 배경은 Canvas 밖에서 그린다. 드래그·애니메이션마다 큰 그라디언트를 다시
                // 래스터화하지 않도록 하기 위한 분리다.
                Rectangle()
                    .fill(RadialGradient(colors: [theme.top, theme.bottom],
                                         center: UnitPoint(x: 0.5, y: -0.15),
                                         startRadius: 40,
                                         endRadius: max(geo.size.width, geo.size.height) * 0.95))

                Canvas { context, _ in
                    var ctx = context
                    ctx.translateBy(x: offset.x, y: offset.y)
                    ctx.scaleBy(x: scale, y: scale)
                    drawBoard(&ctx)
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(scale: scale, offset: offset))
            .simultaneousGesture(tapGesture(scale: scale, offset: offset))
            .accessibilityLabel(Text(L(controller.kind.titleKey)))
            .accessibilityValue(Text("\(L("hud.score")) \(controller.score), \(L("hud.moves")) \(controller.moves)"))
        }
        .onChange(of: controller.revision) { _, _ in
            refreshLayout()
        }
        .task(id: backKey) {
            // 테마가 바뀌면 이전 그림을 즉시 버리고, 새 비트맵이 준비될 때까지는
            // 벡터 폴백으로 그린다. 잘못된 테마가 한 프레임 남지 않는다.
            backImage = nil
            let image = CardBackImage.image(style: controller.settings.back, theme: back,
                                            size: Metrics.cardSize,
                                            displayScale: displayScale)
            if !Task.isCancelled { backImage = image }
        }
        .onDisappear {
            motionTask?.cancel()
            motionTask = nil
        }
    }

    // MARK: 입력

    private func logicalPoint(_ point: CGPoint, scale: CGFloat, offset: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - offset.x) / scale, y: (point.y - offset.y) / scale)
    }

    private func tapGesture(scale: CGFloat, offset: CGPoint) -> some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                let point = logicalPoint(value.location, scale: scale, offset: offset)
                handleTap(at: point)
            }
    }

    private func handleTap(at point: CGPoint) {
        pendingOrigins.removeAll()
        if layout.stockRect.contains(point) {
            controller.tapStock()
            return
        }
        if let spot = layout.spot(at: point) {
            let key = "\(spot.pile)-\(spot.index)"
            if let last = lastTap, last.key == key,
               Date().timeIntervalSince(last.time) < 0.4 {
                lastTap = nil
                controller.doubleTap(pile: spot.pile, index: spot.index)
            } else {
                lastTap = (key, Date())
                controller.tap(pile: spot.pile, index: spot.index)
            }
            return
        }
        if let pile = layout.dropTarget(at: point, kind: controller.kind) {
            controller.tap(pile: pile, index: 0)
        }
    }

    private func dragGesture(scale: CGFloat, offset: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 7)
            .onChanged { value in
                let start = logicalPoint(value.startLocation, scale: scale, offset: offset)
                if drag == nil {
                    guard controller.kind != .pyramid, controller.kind != .triPeaks,
                          controller.status == .playing,
                          let spot = layout.spot(at: start),
                          controller.game.isSelectable(spot.pile, at: spot.index),
                          let run = controller.game.movableRun(from: spot.pile, at: spot.index)
                    else { return }

                    // 애니메이션 중 새 드래그를 시작하면 즉시 최종 위치로 정리한다.
                    motionTask?.cancel()
                    motionTask = nil
                    motion = nil
                    pendingOrigins.removeAll()

                    let rects = run.enumerated().compactMap { offset, _ in
                        layout.cards.first {
                            $0.pile == spot.pile && $0.index == spot.index + offset
                        }?.rect
                    }
                    drag = DragState(pile: spot.pile, index: spot.index, cards: run,
                                     rects: rects, translation: .zero)
                    controller.selection = nil
                }
                drag?.translation = CGSize(width: value.translation.width / scale,
                                           height: value.translation.height / scale)
            }
            .onEnded { value in
                guard let current = drag else { return }
                drag = nil
                let end = logicalPoint(value.location, scale: scale, offset: offset)
                guard let target = layout.dropTarget(at: end, kind: controller.kind),
                      target != current.pile else {
                    pendingOrigins.removeAll()
                    controller.bump()
                    return
                }

                // 놓은 자리에서 목적지로 이어지도록 시작 좌표를 기록한다.
                pendingOrigins.removeAll()
                for (offset, card) in current.cards.enumerated() where offset < current.rects.count {
                    pendingOrigins[card.id] = current.rects[offset]
                        .offsetBy(dx: current.translation.width,
                                  dy: current.translation.height)
                }
                controller.move(from: current.pile, index: current.index, to: target)
            }
    }

    // MARK: 레이아웃·애니메이션

    private func refreshLayout() {
        let old = layout
        let new = BoardLayout.make(game: controller.game, kind: controller.kind)
        layout = new
        startMotion(from: old, to: new)
    }

    private func startMotion(from old: BoardLayout, to new: BoardLayout) {
        motionTask?.cancel()
        motionTask = nil

        guard drag == nil else {
            motion = nil
            pendingOrigins.removeAll()
            return
        }

        let liveIDs = Set(controller.game.piles.flatMap { $0.cards.map(\.id) })
        let items = MotionItem.plan(old: old, new: new, kind: controller.kind,
                                    origins: pendingOrigins, liveIDs: liveIDs)
        pendingOrigins.removeAll()
        guard !items.isEmpty else {
            motion = nil
            return
        }

        let total = items.map { $0.delay + $0.duration }.max() ?? 0
        motion = MotionState(items: items, start: CACurrentMediaTime(), total: total)
        runMotion()
    }

    private func runMotion() {
        motionTask?.cancel()
        guard let state = motion else { return }
        motionTask = Task { @MainActor in
            while !Task.isCancelled {
                let elapsed = CACurrentMediaTime() - state.start
                if elapsed >= state.total { break }
                if var current = motion {
                    current.elapsed = elapsed
                    motion = current
                }
                try? await Task.sleep(nanoseconds: 8_000_000)
            }
            if !Task.isCancelled {
                motion = nil
            }
        }
    }

    private func progress(_ item: MotionItem, elapsed: Double) -> Double {
        guard item.duration > 0 else { return 1 }
        return min(1, max(0, (elapsed - item.delay) / item.duration))
    }

    private func easeOut(_ t: Double) -> Double {
        1 - pow(1 - t, 3)
    }

    private func interpolate(_ from: CGRect, _ to: CGRect, _ t: Double) -> CGRect {
        let f = CGFloat(t)
        return CGRect(x: from.minX + (to.minX - from.minX) * f,
                      y: from.minY + (to.minY - from.minY) * f,
                      width: from.width + (to.width - from.width) * f,
                      height: from.height + (to.height - from.height) * f)
    }

    private func movingIDs() -> Set<Int> {
        guard let motion else { return [] }
        var ids = Set<Int>()
        for item in motion.items where item.kind == .move {
            if progress(item, elapsed: motion.elapsed) < 1 {
                ids.insert(item.id)
            }
        }
        return ids
    }

    // MARK: 그리기

    /// 카드 뒷면은 미리 구운 비트맵만 그린다.
    ///
    /// 벡터 뒷면은 실제 창의 타일 캐시에서 앞면 카드 위로 늦게 합성되어
    /// 검은 마름모가 반복해서 나타났다. 비트맵이 아직 없을 때(첫 프레임)도
    /// 벡터로 되돌아가지 않고, 무늬 없는 단색 뒷면을 임시로 그린다.
    private func drawBack(_ ctx: inout GraphicsContext, rect: CGRect) {
        let image = backImage ?? CardBackImage.cached(style: controller.settings.back,
                                                      theme: back,
                                                      size: Metrics.cardSize,
                                                      displayScale: displayScale)
        if let image {
            drawCardBack(&ctx, rect: rect, style: controller.settings.back,
                         theme: back, image: image)
            return
        }
        ctx.fill(cardRect(rect), with: .color(back.deep))
        ctx.fill(cardRect(rect.insetBy(dx: 5, dy: 5)), with: .color(back.mid))
    }

    private func drawBoard(_ ctx: inout GraphicsContext) {
        for slot in layout.slots {
            drawSlot(&ctx, rect: slot.rect, theme: theme, symbol: slot.symbol)
        }

        if controller.game.count(PileID(.stock, 0)) > 0, layout.stockRect != .zero {
            drawBack(&ctx, rect: layout.stockRect)
            drawStockCount(&ctx, count: controller.game.count(PileID(.stock, 0)),
                           rect: layout.stockRect)
        }

        let moving = movingIDs()
        for spot in layout.cards {
            if let drag, spot.pile == drag.pile, spot.index >= drag.index { continue }
            if moving.contains(spot.card.id) { continue }
            if spot.card.isFaceUp {
                drawCardFace(&ctx, card: spot.card, rect: spot.rect,
                             treasure: controller.isTreasure(spot.card))
            } else {
                drawBack(&ctx, rect: spot.rect)
            }
        }

        drawSelection(&ctx)
        drawHint(&ctx)
        drawMotion(&ctx)

        if let drag {
            for (offset, card) in drag.cards.enumerated() {
                let base: CGRect
                if offset < drag.rects.count {
                    base = drag.rects[offset]
                } else {
                    base = CGRect(x: layout.stockRect.minX, y: layout.stockRect.minY,
                                  width: Metrics.cardW, height: Metrics.cardH)
                }
                let rect = base.offsetBy(dx: drag.translation.width,
                                         dy: drag.translation.height)
                drawCardFace(&ctx, card: card, rect: rect,
                             treasure: controller.isTreasure(card))
            }
        }

        drawMessage(&ctx)
    }

    private func drawMotion(_ ctx: inout GraphicsContext) {
        guard let motion else { return }
        for item in motion.items {
            let p = progress(item, elapsed: motion.elapsed)
            guard p > 0 else { continue }

            let eased = easeOut(p)
            let rect = interpolate(item.from, item.to, eased)
            var local = ctx
            switch item.kind {
            case .move:
                if p >= 1 { continue }
                drawCardFace(&local, card: item.card, rect: rect,
                             treasure: controller.isTreasure(item.card))
            case .remove:
                local.opacity = 1 - eased
                drawCardFace(&local, card: item.card, rect: rect,
                             treasure: controller.isTreasure(item.card))
            }
        }
    }

    private func drawSelection(_ ctx: inout GraphicsContext) {
        guard let selection = controller.selection,
              let rect = layout.selectionRect(pile: selection.pile,
                                              index: selection.index)
        else { return }
        drawHighlight(&ctx, rect: rect)
    }

    private func drawHint(_ ctx: inout GraphicsContext) {
        guard let hint = controller.hint else { return }
        // 힌트는 "카드 1장"이 아니라 실제로 옮겨질 묶음 전체를 보여준다.
        // 카드 1장 크기로 강조하면 28pt씩 겹친 아래 카드들의 상단을 덮어
        // 여러 장이 선택된 것처럼 보인다(유콘 4·3·7·J 사례).
        var source: CGRect?
        if let from = hint.from {
            if let index = hint.cardIndex {
                source = layout.selectionRect(pile: from, index: index)
            } else {
                source = layout.rect(of: from)
            }
        }
        var target: CGRect?
        if let to = hint.to, to != hint.from {
            target = layout.rect(of: to)
        }

        if let source {
            let outer = source.insetBy(dx: -2, dy: -2)
            ctx.fill(Path(roundedRect: outer, cornerRadius: Metrics.cardRadius + 2),
                     with: .color(Palette.accent.opacity(0.10)))
            drawHighlight(&ctx, rect: source, color: Palette.accent, lineWidth: 3)
        }
        if let target {
            let outer = target.insetBy(dx: -2, dy: -2)
            ctx.fill(Path(roundedRect: outer, cornerRadius: Metrics.cardRadius + 2),
                     with: .color(Palette.accent.opacity(0.22)))
            drawHighlight(&ctx, rect: target, color: Palette.accent, lineWidth: 3)
            if let source { drawHintArrow(&ctx, from: source, to: target) }
        }
        if let partner = hint.partner, partner != hint.from, partner != hint.to,
           let rect = layout.rect(of: partner) {
            drawHighlight(&ctx, rect: rect, color: Palette.accent, lineWidth: 3)
        }
    }

    /// 출발 묶음에서 목적지까지 점선 화살표. 목적지가 카드 사이에 묻히지 않게 한다.
    private func drawHintArrow(_ ctx: inout GraphicsContext, from: CGRect, to: CGRect) {
        let fromCenter = CGPoint(x: from.midX, y: from.midY)
        let toCenter = CGPoint(x: to.midX, y: to.midY)
        let start: CGPoint
        let end: CGPoint
        if abs(toCenter.x - fromCenter.x) > (from.width + to.width) / 2 {
            let rightward = toCenter.x > fromCenter.x
            start = CGPoint(x: rightward ? from.maxX : from.minX, y: fromCenter.y)
            end = CGPoint(x: rightward ? to.minX : to.maxX, y: toCenter.y)
        } else {
            let downward = toCenter.y > fromCenter.y
            start = CGPoint(x: fromCenter.x, y: downward ? from.maxY : from.minY)
            end = CGPoint(x: toCenter.x, y: downward ? to.minY : to.maxY)
        }
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        ctx.stroke(line, with: .color(Palette.accent.opacity(0.9)),
                   style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [7, 5]))
        let angle = atan2(end.y - start.y, end.x - start.x)
        let head: CGFloat = 11
        var arrowHead = Path()
        arrowHead.move(to: CGPoint(x: end.x - head * cos(angle - .pi / 7),
                                   y: end.y - head * sin(angle - .pi / 7)))
        arrowHead.addLine(to: end)
        arrowHead.addLine(to: CGPoint(x: end.x - head * cos(angle + .pi / 7),
                                      y: end.y - head * sin(angle + .pi / 7)))
        ctx.stroke(arrowHead, with: .color(Palette.accent),
                   style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }

    private func drawStockCount(_ ctx: inout GraphicsContext, count: Int, rect: CGRect) {
        guard count > 0 else { return }
        let label = Text("\(count)")
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.8))
        ctx.draw(label, at: CGPoint(x: rect.maxX - 6, y: rect.maxY - 4), anchor: .bottomTrailing)
    }

    private func drawMessage(_ ctx: inout GraphicsContext) {
        guard let message = controller.message else { return }
        let width: CGFloat = 520
        let rect = CGRect(x: (BoardLayout.designWidth - width) / 2,
                          y: BoardLayout.designHeight - 46,
                          width: width, height: 32)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 16),
                 with: .color(Color.black.opacity(0.55)))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: 16),
                   with: .color(Color.white.opacity(0.18)), lineWidth: 1)
        let text = Text(message)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Palette.textPrimary)
        ctx.draw(text, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }
}
