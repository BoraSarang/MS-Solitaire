// BoardLayout.swift — 게임별 카드·자리 좌표(1x 논리 좌표).
// 그리기·히트테스트·드래그가 모두 이 좌표를 쓴다.

import SwiftUI
import MSolitaireKit

struct CardSpot: Identifiable {
    let pile: PileID
    let index: Int
    var rect: CGRect
    let card: Card
    let z: Int

    var id: String { "\(pile.kind.rawValue)-\(pile.index)-\(index)" }
}

struct SlotSpot: Identifiable {
    let pile: PileID
    let rect: CGRect
    let symbol: String?

    var id: String { "slot-\(pile.kind.rawValue)-\(pile.index)" }
}

struct BoardLayout {
    static let designWidth: CGFloat = 1080
    static let designHeight: CGFloat = 692

    var cards: [CardSpot] = []
    var slots: [SlotSpot] = []
    var stockRect: CGRect = .zero
    var wasteRect: CGRect = .zero
    var showsWaste: Bool = false

    var designSize: CGSize { CGSize(width: Self.designWidth, height: Self.designHeight) }

    // MARK: 히트테스트

    func spot(at point: CGPoint) -> CardSpot? {
        for spot in cards.reversed() where spot.rect.contains(point) {
            return spot
        }
        return nil
    }

    /// 카드 또는 빈 자리 위의 더미.
    func pile(at point: CGPoint) -> PileID? {
        if let spot = spot(at: point) { return spot.pile }
        for slot in slots where slot.rect.contains(point) { return slot.pile }
        return nil
    }

    /// 선택 테두리 사각형. 런 선택에서 카드마다 테두리를 그리면 다음 카드의
    /// 상단 테두리가 앞 카드 면을 가로질러 줄무늬처럼 보이므로, 선택된 카드가
    /// 실제로 보이는 구간 전체를 감싸는 하나의 사각형을 돌려준다.
    /// 피라미드·트라이픽스는 더미마다 카드가 한 장이라 카드 하나 크기가 된다.
    func selectionRect(pile: PileID, index: Int) -> CGRect? {
        var rect: CGRect?
        for spot in cards where spot.pile == pile && spot.index >= index {
            rect = rect.map { $0.union(spot.rect) } ?? spot.rect
        }
        return rect
    }

    func rect(of pile: PileID) -> CGRect? {
        if let spot = cards.last(where: { $0.pile == pile }) { return spot.rect }
        return slots.first { $0.pile == pile }?.rect
    }

    /// 카드·자리 위가 아니어도 같은 열의 빈 공간이면 그 열을 목적지로 본다.
    func dropTarget(at point: CGPoint, kind: GameKind) -> PileID? {
        if let pile = pile(at: point) { return pile }
        let columns: Int
        switch kind {
        case .klondike: columns = 7
        case .freeCell: columns = 8
        case .spider: columns = 10
        case .golf: columns = 7
        case .yukon: columns = 7
        case .pyramid, .triPeaks: return nil
        }
        guard point.y >= Self.tableauY - 12 else { return nil }
        for index in 0..<columns {
            let x = Self.columnX(index, columns: columns)
            if point.x >= x - 4 && point.x <= x + Self.cardW + 4 {
                return PileID(.tableau, index)
            }
        }
        return nil
    }

    // MARK: 생성

    static func make(game: BaseGame, kind: GameKind) -> BoardLayout {
        var layout = BoardLayout()
        switch kind {
        case .klondike: layout.buildKlondike(game)
        case .freeCell: layout.buildFreeCell(game)
        case .spider: layout.buildSpider(game)
        case .pyramid: layout.buildPyramid(game)
        case .triPeaks: layout.buildTriPeaks(game)
        case .golf: layout.buildGolf(game)
        case .yukon: layout.buildYukon(game)
        }
        return layout
    }

    // MARK: 공통 도우미

    private static let cardW = Metrics.cardW
    private static let cardH = Metrics.cardH
    private static let topY: CGFloat = 32
    private static let tableauY: CGFloat = 180
    private static let bottomLimit: CGFloat = designHeight - 8

    private static func columnX(_ column: Int, columns: Int) -> CGFloat {
        let total = CGFloat(columns) * cardW + CGFloat(columns - 1) * Metrics.gap
        let left = (designWidth - total) / 2
        return left + CGFloat(column) * (cardW + Metrics.gap)
    }

    private static func centeredX(_ totalWidth: CGFloat) -> CGFloat {
        (designWidth - totalWidth) / 2
    }

    private mutating func addCards(_ pile: PileID, _ cards: [Card],
                                   start: CGPoint, faceDownDY: CGFloat,
                                   faceUpDY: CGFloat, zBase: Int = 0) {
        guard !cards.isEmpty else { return }
        var steps: [CGFloat] = []
        for i in 0..<(cards.count - 1) {
            steps.append(cards[i].isFaceUp ? faceUpDY : faceDownDY)
        }
        let needed = steps.reduce(0, +)
        let available = Self.bottomLimit - start.y - Self.cardH
        var scale: CGFloat = 1
        if needed > available, needed > 0 {
            scale = max(0.12, available / needed)
        }
        var y = start.y
        for (i, card) in cards.enumerated() {
            let rect = CGRect(x: start.x, y: y, width: Self.cardW, height: Self.cardH)
            self.cards.append(CardSpot(pile: pile, index: i, rect: rect, card: card, z: zBase + i))
            if i < steps.count {
                y += max(4, steps[i] * scale)
            }
        }
    }

    private func topCards(_ pile: PileID, game: BaseGame, at origin: CGPoint) -> [Card] {
        game.pile(pile)
    }

    // MARK: Klondike

    private mutating func buildKlondike(_ game: BaseGame) {
        let stock = PileID(.stock, 0)
        let waste = PileID(.waste, 0)
        stockRect = CGRect(x: Self.columnX(0, columns: 7), y: Self.topY,
                           width: Self.cardW, height: Self.cardH)
        wasteRect = CGRect(x: Self.columnX(1, columns: 7), y: Self.topY,
                           width: Self.cardW, height: Self.cardH)
        slots.append(SlotSpot(pile: stock, rect: stockRect, symbol: nil))
        slots.append(SlotSpot(pile: waste, rect: wasteRect, symbol: nil))

        for i in 0..<4 {
            let id = PileID(.foundation, i)
            let rect = CGRect(x: Self.columnX(3 + i, columns: 7), y: Self.topY,
                              width: Self.cardW, height: Self.cardH)
            slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            for (index, card) in game.pile(id).enumerated() {
                cards.append(CardSpot(pile: id, index: index, rect: rect, card: card, z: index))
            }
        }

        // 1장 모드는 맨 위 1장만, 3장 모드는 이번에 넘긴 최대 3장을 같은 간격으로 펼친다.
        // (기준 rect를 고정해야 간격이 20→40처럼 누적되지 않는다.)
        let wasteCards = game.pile(waste)
        if !wasteCards.isEmpty {
            let fanCount = game.options.klondikeDraw == 3 ? 3 : 1
            let shown = Array(wasteCards.suffix(min(fanCount, wasteCards.count)))
            let base = wasteCards.count - shown.count
            let origin = wasteRect
            let fan = style(for: .klondike).wasteFan
            for (offset, card) in shown.enumerated() {
                let rect = CGRect(x: origin.minX + CGFloat(offset) * fan, y: origin.minY,
                                  width: Self.cardW, height: Self.cardH)
                cards.append(CardSpot(pile: waste, index: base + offset, rect: rect, card: card, z: offset))
            }
        }

        for i in 0..<7 {
            let id = PileID(.tableau, i)
            let start = CGPoint(x: Self.columnX(i, columns: 7), y: Self.tableauY)
            slots.append(SlotSpot(pile: id,
                                  rect: CGRect(x: start.x, y: start.y,
                                               width: Self.cardW, height: Self.cardH),
                                  symbol: nil))
            addCards(id, game.pile(id), start: start, faceDownDY: 8, faceUpDY: 28, zBase: 10 + i)
        }
    }

    // MARK: FreeCell

    private mutating func buildFreeCell(_ game: BaseGame) {
        for i in 0..<4 {
            let id = PileID(.freeCell, i)
            let rect = CGRect(x: Self.columnX(i, columns: 8), y: Self.topY,
                              width: Self.cardW, height: Self.cardH)
            slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            for (index, card) in game.pile(id).enumerated() {
                cards.append(CardSpot(pile: id, index: index, rect: rect, card: card, z: index))
            }
        }
        for i in 0..<4 {
            let id = PileID(.foundation, i)
            let rect = CGRect(x: Self.columnX(4 + i, columns: 8), y: Self.topY,
                              width: Self.cardW, height: Self.cardH)
            slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            for (index, card) in game.pile(id).enumerated() {
                cards.append(CardSpot(pile: id, index: index, rect: rect, card: card, z: index))
            }
        }
        for i in 0..<8 {
            let id = PileID(.tableau, i)
            let start = CGPoint(x: Self.columnX(i, columns: 8), y: Self.tableauY)
            slots.append(SlotSpot(pile: id,
                                  rect: CGRect(x: start.x, y: start.y,
                                               width: Self.cardW, height: Self.cardH),
                                  symbol: nil))
            addCards(id, game.pile(id), start: start, faceDownDY: 24, faceUpDY: 26, zBase: 10 + i)
        }
    }

    // MARK: Spider

    private mutating func buildSpider(_ game: BaseGame) {
        for i in 0..<8 {
            let id = PileID(.foundation, i)
            let rect = CGRect(x: Self.columnX(i, columns: 10), y: Self.topY,
                              width: Self.cardW, height: Self.cardH)
            slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            for (index, card) in game.pile(id).enumerated() {
                cards.append(CardSpot(pile: id, index: index, rect: rect, card: card, z: index))
            }
        }
        let stock = PileID(.stock, 0)
        stockRect = CGRect(x: Self.columnX(9, columns: 10), y: Self.topY,
                           width: Self.cardW, height: Self.cardH)
        slots.append(SlotSpot(pile: stock, rect: stockRect, symbol: nil))

        for i in 0..<10 {
            let id = PileID(.tableau, i)
            let start = CGPoint(x: Self.columnX(i, columns: 10), y: Self.tableauY)
            slots.append(SlotSpot(pile: id,
                                  rect: CGRect(x: start.x, y: start.y,
                                               width: Self.cardW, height: Self.cardH),
                                  symbol: nil))
            addCards(id, game.pile(id), start: start, faceDownDY: 8, faceUpDY: 30, zBase: 10 + i)
        }
    }

    // MARK: Pyramid

    private mutating func buildPyramid(_ game: BaseGame) {
        // 카드가 보이는 가로 폭을 넓힌다. 행 간격이 카드 폭에 가까울수록 덜 겹친다.
        let spacing: CGFloat = 120
        let startY: CGFloat = 48
        let rowStep: CGFloat = 58

        func slotRect(_ index: Int) -> CGRect {
            let row = Pyramid.row(of: index)
            let position = index - Pyramid.rowStart(row)
            let width = Self.cardW + CGFloat(row) * spacing
            let left = (Self.designWidth - width) / 2
            return CGRect(x: left + CGFloat(position) * spacing,
                          y: startY + CGFloat(row) * rowStep,
                          width: Self.cardW, height: Self.cardH)
        }

        for index in 0..<Pyramid.slotCount {
            let id = PileID(.pyramid, index)
            let rect = slotRect(index)
            let pile = game.pile(id)
            if pile.isEmpty {
                slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            } else {
                cards.append(CardSpot(pile: id, index: 0, rect: rect, card: pile[0], z: index))
            }
        }

        // 스톡·웨이스트는 아래쪽 가운데.
        let total = Self.cardW * 3 + Metrics.gap * 2
        let left = (Self.designWidth - total) / 2
        let y: CGFloat = 512
        stockRect = CGRect(x: left, y: y, width: Self.cardW, height: Self.cardH)
        wasteRect = CGRect(x: left + Self.cardW + Metrics.gap * 2, y: y,
                           width: Self.cardW, height: Self.cardH)
        slots.append(SlotSpot(pile: PileID(.stock, 0), rect: stockRect, symbol: nil))
        slots.append(SlotSpot(pile: PileID(.waste, 0), rect: wasteRect, symbol: nil))
        // MS와 같이 스톡 맨 위 카드는 앞면으로 보이며 짝 대상이다.
        if let top = game.topCard(PileID(.stock, 0)) {
            cards.append(CardSpot(pile: PileID(.stock, 0),
                                  index: game.count(PileID(.stock, 0)) - 1,
                                  rect: stockRect, card: top, z: 950))
        }
        if let top = game.topCard(PileID(.waste, 0)) {
            cards.append(CardSpot(pile: PileID(.waste, 0),
                                  index: game.count(PileID(.waste, 0)) - 1,
                                  rect: wasteRect, card: top, z: 900))
        }
        showsWaste = true
    }

    // MARK: TriPeaks

    private mutating func buildTriPeaks(_ game: BaseGame) {
        let step: CGFloat = Metrics.cardW + Metrics.gap
        let startY: CGFloat = 56
        let rowStep: CGFloat = 86
        let span = 9 * step + Self.cardW
        let left = (Self.designWidth - span) / 2

        for index in 0..<TriPeaks.slotCount {
            let id = PileID(.peak, index)
            let x = left + TriPeaks.x(of: index) * step
            let y = startY + CGFloat(TriPeaks.row(of: index)) * rowStep
            let rect = CGRect(x: x, y: y, width: Self.cardW, height: Self.cardH)
            let pile = game.pile(id)
            if pile.isEmpty {
                slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            } else {
                cards.append(CardSpot(pile: id, index: 0, rect: rect, card: pile[0], z: index))
            }
        }

        let total = Self.cardW * 3 + Metrics.gap * 2
        let centerLeft = (Self.designWidth - total) / 2
        let y: CGFloat = 506
        stockRect = CGRect(x: centerLeft, y: y, width: Self.cardW, height: Self.cardH)
        wasteRect = CGRect(x: centerLeft + Self.cardW + Metrics.gap * 2, y: y,
                           width: Self.cardW, height: Self.cardH)
        slots.append(SlotSpot(pile: PileID(.stock, 0), rect: stockRect, symbol: nil))
        slots.append(SlotSpot(pile: PileID(.waste, 0), rect: wasteRect, symbol: nil))
        if let top = game.topCard(PileID(.waste, 0)) {
            cards.append(CardSpot(pile: PileID(.waste, 0),
                                  index: game.count(PileID(.waste, 0)) - 1,
                                  rect: wasteRect, card: top, z: 900))
        }
        showsWaste = true
    }

    // MARK: Golf

    private mutating func buildGolf(_ game: BaseGame) {
        let step = Self.cardW + Metrics.gap
        let span = CGFloat(Golf.columns) * step - Metrics.gap
        let left = (Self.designWidth - span) / 2
        let startY: CGFloat = 52

        for column in 0..<Golf.columns {
            let id = PileID(.tableau, column)
            let rect = CGRect(x: left + CGFloat(column) * step, y: startY,
                              width: Self.cardW, height: Self.cardH)
            addCards(id, game.pile(id), start: rect.origin,
                     faceDownDY: 0, faceUpDY: 24)
        }

        let total = Self.cardW * 2 + Metrics.gap * 2
        let centerLeft = (Self.designWidth - total) / 2
        let y: CGFloat = 470
        stockRect = CGRect(x: centerLeft, y: y, width: Self.cardW, height: Self.cardH)
        wasteRect = CGRect(x: centerLeft + Self.cardW + Metrics.gap * 2, y: y,
                           width: Self.cardW, height: Self.cardH)
        slots.append(SlotSpot(pile: PileID(.stock, 0), rect: stockRect, symbol: nil))
        slots.append(SlotSpot(pile: PileID(.waste, 0), rect: wasteRect, symbol: nil))
        if let top = game.topCard(PileID(.stock, 0)) {
            cards.append(CardSpot(pile: PileID(.stock, 0),
                                  index: game.count(PileID(.stock, 0)) - 1,
                                  rect: stockRect, card: top, z: 950))
        }
        if let top = game.topCard(PileID(.waste, 0)) {
            cards.append(CardSpot(pile: PileID(.waste, 0),
                                  index: game.count(PileID(.waste, 0)) - 1,
                                  rect: wasteRect, card: top, z: 900))
        }
        showsWaste = true
    }

    // MARK: Yukon

    private mutating func buildYukon(_ game: BaseGame) {
        let total = CGFloat(4) * Self.cardW + CGFloat(3) * Metrics.gap
        let left = Self.centeredX(total)
        for i in 0..<4 {
            let id = PileID(.foundation, i)
            let rect = CGRect(x: left + CGFloat(i) * (Self.cardW + Metrics.gap),
                              y: Self.topY, width: Self.cardW, height: Self.cardH)
            slots.append(SlotSpot(pile: id, rect: rect, symbol: nil))
            for (index, card) in game.pile(id).enumerated() {
                cards.append(CardSpot(pile: id, index: index, rect: rect,
                                      card: card, z: index))
            }
        }

        for column in 0..<Yukon.columns {
            let id = PileID(.tableau, column)
            let start = CGPoint(x: Self.columnX(column, columns: Yukon.columns),
                                y: Self.tableauY)
            addCards(id, game.pile(id), start: start,
                     faceDownDY: 8, faceUpDY: 28, zBase: 100)
        }
    }
}
