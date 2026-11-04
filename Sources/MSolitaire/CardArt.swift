// CardArt.swift — 카드 앞면·뒷면·빈 자리를 Canvas로 직접 그린다(이미지 파일 없음).

import SwiftUI
import MSolitaireKit

enum CardFonts {
    static let corner = Font.system(size: 13, weight: .bold)
    static let court = Font.system(size: 30, weight: .bold)
}

func smoothClosedPath(_ points: [CGPoint]) -> Path {
    var path = Path()
    let n = points.count
    guard n >= 3 else { return path }
    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
    path.move(to: mid(points[n - 1], points[0]))
    for i in 0..<n {
        let control = points[i]
        let end = mid(points[i], points[(i + 1) % n])
        path.addQuadCurve(to: end, control: control)
    }
    path.closeSubpath()
    return path
}

func drawSuit(_ ctx: inout GraphicsContext, suit: Suit, cx: CGFloat, cy: CGFloat,
              size: CGFloat, color: Color) {
    let s = size
    switch suit {
    case .diamonds:
        ctx.fill(smoothClosedPath([
            CGPoint(x: cx, y: cy - s / 2), CGPoint(x: cx + s / 2, y: cy),
            CGPoint(x: cx, y: cy + s / 2), CGPoint(x: cx - s / 2, y: cy),
        ]), with: .color(color))
    case .hearts:
        ctx.fill(smoothClosedPath([
            CGPoint(x: cx, y: cy + s * 0.45),
            CGPoint(x: cx - s * 0.50, y: cy + s * 0.00), CGPoint(x: cx - s * 0.45, y: cy - s * 0.30),
            CGPoint(x: cx - s * 0.18, y: cy - s * 0.34), CGPoint(x: cx, y: cy - s * 0.12),
            CGPoint(x: cx + s * 0.18, y: cy - s * 0.34), CGPoint(x: cx + s * 0.45, y: cy - s * 0.30),
            CGPoint(x: cx + s * 0.50, y: cy + s * 0.00),
        ]), with: .color(color))
    case .spades:
        var head = Path()
        head.move(to: CGPoint(x: cx, y: cy - s * 0.50))
        head.addCurve(to: CGPoint(x: cx + s * 0.46, y: cy + s * 0.03),
                      control1: CGPoint(x: cx + s * 0.12, y: cy - s * 0.34),
                      control2: CGPoint(x: cx + s * 0.46, y: cy - s * 0.13))
        head.addCurve(to: CGPoint(x: cx, y: cy + s * 0.11),
                      control1: CGPoint(x: cx + s * 0.46, y: cy + s * 0.24),
                      control2: CGPoint(x: cx + s * 0.18, y: cy + s * 0.22))
        head.addCurve(to: CGPoint(x: cx - s * 0.46, y: cy + s * 0.03),
                      control1: CGPoint(x: cx - s * 0.18, y: cy + s * 0.22),
                      control2: CGPoint(x: cx - s * 0.46, y: cy + s * 0.24))
        head.addCurve(to: CGPoint(x: cx, y: cy - s * 0.50),
                      control1: CGPoint(x: cx - s * 0.46, y: cy - s * 0.13),
                      control2: CGPoint(x: cx - s * 0.12, y: cy - s * 0.34))
        head.closeSubpath()
        ctx.fill(head, with: .color(color))

        var stem = Path()
        stem.move(to: CGPoint(x: cx - s * 0.10, y: cy + s * 0.04))
        stem.addLine(to: CGPoint(x: cx + s * 0.10, y: cy + s * 0.04))
        stem.addLine(to: CGPoint(x: cx + s * 0.20, y: cy + s * 0.48))
        stem.addQuadCurve(to: CGPoint(x: cx - s * 0.20, y: cy + s * 0.48),
                          control: CGPoint(x: cx, y: cy + s * 0.36))
        stem.closeSubpath()
        ctx.fill(stem, with: .color(color))
    case .clubs:
        let r = s * 0.23
        for (dx, dy) in [(0.0, -s * 0.21), (-s * 0.27, s * 0.10), (s * 0.27, s * 0.10)] {
            ctx.fill(Path(ellipseIn: CGRect(x: cx + dx - r, y: cy + dy - r,
                                            width: r * 2, height: r * 2)),
                     with: .color(color))
        }
        var stem = Path()
        stem.move(to: CGPoint(x: cx - s * 0.10, y: cy + s * 0.06))
        stem.addLine(to: CGPoint(x: cx + s * 0.10, y: cy + s * 0.06))
        stem.addLine(to: CGPoint(x: cx + s * 0.19, y: cy + s * 0.48))
        stem.addQuadCurve(to: CGPoint(x: cx - s * 0.19, y: cy + s * 0.48),
                          control: CGPoint(x: cx, y: cy + s * 0.37))
        stem.closeSubpath()
        ctx.fill(stem, with: .color(color))
    }
}

func cardRect(_ rect: CGRect) -> Path {
    Path(roundedRect: rect, cornerRadius: Metrics.cardRadius)
}

func drawSlot(_ ctx: inout GraphicsContext, rect: CGRect, theme: TableTheme, symbol: String? = nil) {
    ctx.fill(cardRect(rect), with: .color(theme.slotFill))
    ctx.stroke(cardRect(rect), with: .color(theme.slotLine), lineWidth: 2)
    if let symbol {
        ctx.draw(Text(symbol).font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(theme.slotLine.opacity(0.65)),
                 at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }
}

func drawHighlight(_ ctx: inout GraphicsContext, rect: CGRect, color: Color = Palette.accent,
                   lineWidth: CGFloat = 3) {
    let outer = rect.insetBy(dx: -2, dy: -2)
    ctx.stroke(Path(roundedRect: outer, cornerRadius: Metrics.cardRadius + 2),
               with: .color(color), lineWidth: lineWidth)
}

func drawCardFace(_ ctx: inout GraphicsContext, card: Card, rect: CGRect) {
    let color = card.isRed ? Palette.red : Palette.black
    let x = rect.minX, y = rect.minY
    ctx.fill(cardRect(rect), with: .color(Palette.cardFace))
    ctx.stroke(cardRect(rect), with: .color(Palette.cardLine), lineWidth: 1)

    ctx.draw(Text(card.rank.label).font(CardFonts.corner).foregroundStyle(color),
             at: CGPoint(x: x + 7, y: y + 5), anchor: .topLeading)
    drawSuit(&ctx, suit: card.suit, cx: x + 12, cy: y + 28, size: 12, color: color)
    ctx.draw(Text(card.rank.label).font(CardFonts.corner).foregroundStyle(color),
             at: CGPoint(x: x + rect.width - 7, y: y + rect.height - 5), anchor: .bottomTrailing)
    drawSuit(&ctx, suit: card.suit, cx: x + rect.width - 12, cy: y + rect.height - 28,
             size: 12, color: color)

    if card.rank.rawValue <= 10 {
        let size = pipSize[card.rank.rawValue] ?? 20
        let inset: CGFloat = card.rank.rawValue >= 9 ? 30 : 26
        let insetY: CGFloat = card.rank.rawValue >= 9 ? 29 : 26
        let ax0 = x + inset, ay0 = y + insetY
        let ax1 = x + rect.width - inset, ay1 = y + rect.height - insetY
        for (fx, fy) in pips[card.rank.rawValue] ?? [] {
            drawSuit(&ctx, suit: card.suit,
                     cx: ax0 + (ax1 - ax0) * fx, cy: ay0 + (ay1 - ay0) * fy,
                     size: size, color: color)
        }
    } else {
        let inner = CGRect(x: x + 14, y: y + 16, width: rect.width - 28, height: rect.height - 32)
        ctx.stroke(Path(roundedRect: inner, cornerRadius: 5), with: .color(color), lineWidth: 1)
        ctx.draw(Text(card.rank.label).font(CardFonts.court).foregroundStyle(color),
                 at: CGPoint(x: rect.midX, y: rect.midY - 14), anchor: .center)
        drawSuit(&ctx, suit: card.suit, cx: rect.midX, cy: rect.midY + 26, size: 20, color: color)
    }
}

func drawCardBack(_ ctx: inout GraphicsContext, rect: CGRect, style: String, theme: BackTheme) {
    let x = rect.minX, y = rect.minY
    ctx.fill(cardRect(rect), with: .color(theme.deep))
    ctx.stroke(cardRect(rect), with: .color(theme.deep.opacity(0.8)), lineWidth: 1)
    ctx.fill(cardRect(rect.insetBy(dx: 5, dy: 5)), with: .color(theme.mid))

    let x0 = x + 8, y0 = y + 8, x1 = x + rect.width - 8, y1 = y + rect.height - 8
    let cx = rect.midX, cy = rect.midY

    switch style {
    case "rays":
        drawBackRays(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, cx: cx, cy: cy, color: theme.line)
    case "dots":
        drawBackDots(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, line: theme.line, hilite: theme.hilite)
    case "chevron":
        drawBackChevron(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, color: theme.line)
    case "stars":
        drawBackStars(&ctx, x0: x0, y0: y0, x1: x1, y1: y1,
                      line: theme.line, hilite: theme.hilite)
    case "waves":
        drawBackWaves(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, color: theme.line)
    default:
        drawBackLattice(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, color: theme.line)
    }

    let inner = CGRect(x: x + 17, y: y + 17, width: rect.width - 34, height: rect.height - 34)
    ctx.stroke(Path(roundedRect: inner, cornerRadius: 4), with: .color(theme.hilite), lineWidth: 1)

    switch style {
    case "rays", "waves":
        let r = CGRect(x: cx - 16, y: cy - 16, width: 32, height: 32)
        ctx.fill(Path(ellipseIn: r), with: .color(theme.deep))
        ctx.stroke(Path(ellipseIn: r), with: .color(theme.hilite), lineWidth: 1)
    case "stars":
        drawBackStar(&ctx, cx: cx, cy: cy, size: 17, color: theme.hilite)
        drawBackStar(&ctx, cx: cx, cy: cy, size: 9, color: theme.deep)
    default:
        ctx.fill(smoothClosedPath([
            CGPoint(x: cx, y: cy - 19), CGPoint(x: cx + 19, y: cy),
            CGPoint(x: cx, y: cy + 19), CGPoint(x: cx - 19, y: cy),
        ]), with: .color(theme.deep))
        ctx.stroke(smoothClosedPath([
            CGPoint(x: cx, y: cy - 19), CGPoint(x: cx + 19, y: cy),
            CGPoint(x: cx, y: cy + 19), CGPoint(x: cx - 19, y: cy),
        ]), with: .color(theme.hilite), lineWidth: 1)
    }
}

private func drawBackLattice(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                             x1: CGFloat, y1: CGFloat, color: Color) {
    let step: CGFloat = 11
    let width = x1 - x0, height = y1 - y0
    var path = Path()
    let count = Int((width + height) / step) + 2
    for d in 0..<count {
        let start = x0 + CGFloat(d) * step - height
        path.move(to: CGPoint(x: start, y: y0))
        path.addLine(to: CGPoint(x: start + height, y: y1))
        path.move(to: CGPoint(x: start, y: y1))
        path.addLine(to: CGPoint(x: start + height, y: y0))
    }
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: width, height: height)))
    inner.stroke(path, with: .color(color), lineWidth: 1)
}

private func drawBackRays(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                          x1: CGFloat, y1: CGFloat, cx: CGFloat, cy: CGFloat, color: Color) {
    var path = Path()
    for deg in stride(from: 0, to: 360, by: 12) {
        let rad = CGFloat(deg) * .pi / 180
        let dx = cos(rad), dy = sin(rad)
        let tx = dx > 1e-9 ? (x1 - cx) / dx : (dx < -1e-9 ? (x0 - cx) / dx : 1e9)
        let ty = dy > 1e-9 ? (y1 - cy) / dy : (dy < -1e-9 ? (y0 - cy) / dy : 1e9)
        let t = min(abs(tx), abs(ty))
        path.move(to: CGPoint(x: cx, y: cy))
        path.addLine(to: CGPoint(x: cx + dx * t, y: cy + dy * t))
    }
    ctx.stroke(path, with: .color(color), lineWidth: 1)
}

private func drawBackDots(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                           x1: CGFloat, y1: CGFloat, line: Color, hilite: Color) {
    let stepX: CGFloat = 13, stepY: CGFloat = 10, s: CGFloat = 5
    var row = 0
    var y = y0 + stepY
    while y <= y1 - 3 {
        var x = x0 + 6 + (row % 2 == 1 ? stepX / 2 : 0)
        var col = 0
        while x <= x1 - 4 {
            if x - s >= x0 && x + s <= x1 && y - s >= y0 && y + s <= y1 {
                let fill = (row + col) % 2 == 0 ? hilite : line
                ctx.fill(smoothClosedPath([
                    CGPoint(x: x, y: y - s), CGPoint(x: x + s, y: y),
                    CGPoint(x: x, y: y + s), CGPoint(x: x - s, y: y),
                ]), with: .color(fill))
            }
            x += stepX
            col += 1
        }
        y += stepY
        row += 1
    }
}

private func drawBackChevron(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                             x1: CGFloat, y1: CGFloat, color: Color) {
    let stepX: CGFloat = 12, stepY: CGFloat = 9
    var path = Path()
    var row = 0
    var y = y0 + 2
    while y <= y1 {
        var x = x0 + (row % 2 == 0 ? 0 : -6)
        while x <= x1 + 6 {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + 6, y: y + 5))
            path.addLine(to: CGPoint(x: x + 12, y: y))
            x += stepX
        }
        y += stepY
        row += 1
    }
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)))
    inner.stroke(path, with: .color(color), lineWidth: 1)
}

private func drawBackStars(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                           x1: CGFloat, y1: CGFloat, line: Color, hilite: Color) {
    let stepX: CGFloat = 11, stepY: CGFloat = 10
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)))

    var row = 0
    var y = y0 + 4
    while y <= y1 {
        var col = 0
        var x = x0 + 4 + (row % 2 == 0 ? 0 : stepX / 2)
        while x <= x1 {
            let hash = (row &* 73 &+ col &* 151 &+ 17) & 0xFF
            if hash % 5 < 2 {
                drawBackStar(&inner, cx: x, cy: y,
                             size: hash % 3 == 0 ? 3.2 : 2.2,
                             color: hash % 2 == 0 ? hilite : line)
            }
            x += stepX
            col += 1
        }
        y += stepY
        row += 1
    }
}

private func drawBackStar(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat,
                          size: CGFloat, color: Color) {
    let points = [
        CGPoint(x: cx, y: cy - size),
        CGPoint(x: cx + size * 0.28, y: cy - size * 0.28),
        CGPoint(x: cx + size, y: cy),
        CGPoint(x: cx + size * 0.28, y: cy + size * 0.28),
        CGPoint(x: cx, y: cy + size),
        CGPoint(x: cx - size * 0.28, y: cy + size * 0.28),
        CGPoint(x: cx - size, y: cy),
        CGPoint(x: cx - size * 0.28, y: cy - size * 0.28),
    ]
    var path = Path()
    path.addLines(points)
    path.closeSubpath()
    ctx.fill(path, with: .color(color))
}

private func drawBackWaves(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                           x1: CGFloat, y1: CGFloat, color: Color) {
    var path = Path()
    var row = 0
    var y = y0 + 2
    while y <= y1 {
        var x = x0 - 10
        path.move(to: CGPoint(x: x, y: y))
        while x < x1 + 10 {
            let lift: CGFloat = row % 2 == 0 ? 4 : -4
            path.addQuadCurve(to: CGPoint(x: x + 12, y: y),
                              control: CGPoint(x: x + 6, y: y + lift))
            x += 12
        }
        y += 9
        row += 1
    }
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)))
    inner.stroke(path, with: .color(color), lineWidth: 1)
}
