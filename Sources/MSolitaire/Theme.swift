// Theme.swift — 치수·색·테마·카드 무늬 배치.

import SwiftUI
import MSolitaireKit

enum Metrics {
    static let cardW: CGFloat = 80
    static let cardH: CGFloat = 112
    static let cardRadius: CGFloat = 7
    static let gap: CGFloat = 14
    static let margin: CGFloat = 24
    static let topBar: CGFloat = 52
    static let bottomBar: CGFloat = 56
    static let windowW: CGFloat = 1080
    static let windowH: CGFloat = 760
    static var boardH: CGFloat { windowH - topBar - bottomBar }
    static var cardSize: CGSize { CGSize(width: cardW, height: cardH) }

    /// 시트 높이. 창·화면이 작으면 그만큼 줄이고, 넘치는 내용은 시트 안에서 스크롤한다.
    /// 시트는 부모 창의 제목 표시줄 아래에 붙고 창 아래로 넘치면 잘리므로 창 높이를 먼저 본다.
    /// - Parameters:
    ///   - ideal: 원래 쓰던 높이(예: 720).
    ///   - available: 쓸 수 있는 높이. 생략하면 지금 창(없으면 화면)에서 계산한다.
    ///   - minimum: 이보다 작게 줄이지는 않는다.
    static func sheetHeight(_ ideal: CGFloat,
                            available: CGFloat? = nil,
                            minimum: CGFloat = 480) -> CGFloat {
        var space = available
        if space == nil {
            // `NSApp`은 자체 검사(창 없는 실행)에서 nil이라 강제 해제하면 안 된다.
            let app = NSApplication.shared
            if let window = app.mainWindow, window.sheetParent == nil,
               window.frame.height > 240 {
                // 제목 표시줄과 시트 여백을 대략 44pt로 잡는다.
                space = window.frame.height - 44
            } else if let screen = NSScreen.main?.visibleFrame.height {
                // 메뉴 막대·독·시트 여백을 대략 110pt로 잡는다.
                space = screen - 110
            }
        }
        guard let space else { return ideal }
        return max(minimum, min(ideal, space))
    }
}

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        var text = hex
        if text.hasPrefix("#") { text.removeFirst() }
        Scanner(string: text).scanHexInt64(&value)
        self.init(.sRGB,
                  red: Double((value >> 16) & 0xff) / 255.0,
                  green: Double((value >> 8) & 0xff) / 255.0,
                  blue: Double(value & 0xff) / 255.0,
                  opacity: 1.0)
    }

    /// 배경 hex에 따라 읽기 쉬운 글자색을 고른다(밝은 금색 → 어두운 글자).
    static func ink(onHex hex: String) -> Color {
        var value: UInt64 = 0
        var text = hex
        if text.hasPrefix("#") { text.removeFirst() }
        Scanner(string: text).scanHexInt64(&value)
        func channel(_ shift: UInt64) -> Double {
            let c = Double((value >> shift) & 0xff) / 255.0
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        return luminance > 0.30 ? Palette.darkInk : .white
    }
}

enum Palette {
    static let cardFace = Color.white
    static let cardLine = Color(hex: "#C9CDD2")
    static let red = Color(hex: "#C8102E")
    static let black = Color(hex: "#171A1F")
    static let chrome = Color(hex: "#0D1410")
    static let chromeLine = Color(hex: "#C9A96A")
    static let accent = Color(hex: "#F2C14E")
    /// 밝은 금색 버튼 위에 쓰는 어두운 글자(대비 4.5:1 이상).
    static let darkInk = Color(hex: "#1C1408")
    static let textPrimary = Color(hex: "#F6F3EA")
    static let textDim = Color(hex: "#B9C4B6")
    static let danger = Color(hex: "#E5484D")
    /// 오늘의 보물 카드 금테·보물 칩.
    static let treasure = Color(hex: "#E0B84C")
    static let controlBG = Color.white.opacity(0.10)
    static let controlHover = Color.white.opacity(0.18)
    static let controlFG = Color(hex: "#F6F3EA")
    static let controlDisabled = Color(hex: "#7F8C80")
}

struct TableTheme {
    let titleKey: String
    let top: Color
    let bottom: Color
    let slotFill: Color
    let slotLine: Color
}

let tableThemes: [String: TableTheme] = [
    "green": TableTheme(titleKey: "theme.green",
                        top: Color(hex: "#0E7A43"), bottom: Color(hex: "#054225"),
                        slotFill: Color.black.opacity(0.16), slotLine: Color.white.opacity(0.30)),
    "blue": TableTheme(titleKey: "theme.blue",
                       top: Color(hex: "#12507D"), bottom: Color(hex: "#072538"),
                       slotFill: Color.black.opacity(0.18), slotLine: Color.white.opacity(0.28)),
    "dark": TableTheme(titleKey: "theme.dark",
                       top: Color(hex: "#2A2E34"), bottom: Color(hex: "#121418"),
                       slotFill: Color.black.opacity(0.30), slotLine: Color.white.opacity(0.20)),
    "wine": TableTheme(titleKey: "theme.wine",
                       top: Color(hex: "#7A1533"), bottom: Color(hex: "#310716"),
                       slotFill: Color.black.opacity(0.20), slotLine: Color.white.opacity(0.26)),
    "ocean": TableTheme(titleKey: "theme.ocean",
                        top: Color(hex: "#0B5D6B"), bottom: Color(hex: "#052A31"),
                        slotFill: Color.black.opacity(0.22), slotLine: Color.white.opacity(0.26)),
    "plum": TableTheme(titleKey: "theme.plum",
                       top: Color(hex: "#4E2169"), bottom: Color(hex: "#1E0A2E"),
                       slotFill: Color.black.opacity(0.22), slotLine: Color.white.opacity(0.26)),
    "royal": TableTheme(titleKey: "theme.royal",
                        top: Color(hex: "#2B1B63"), bottom: Color(hex: "#120A31"),
                        slotFill: Color.black.opacity(0.24), slotLine: Color(hex: "#D9C27A").opacity(0.42)),
    "ember": TableTheme(titleKey: "theme.ember",
                        top: Color(hex: "#8C2D0F"), bottom: Color(hex: "#3B0E03"),
                        slotFill: Color.black.opacity(0.24), slotLine: Color(hex: "#F2C08A").opacity(0.42)),
]
let tableKeys = ["green", "blue", "dark", "wine", "ocean", "plum", "royal", "ember"]

struct BackTheme {
    let titleKey: String
    let deep: Color
    let mid: Color
    let line: Color
    let hilite: Color
}

let backThemes: [String: BackTheme] = [
    "lattice": BackTheme(titleKey: "back.lattice", deep: Color(hex: "#123A72"),
                         mid: Color(hex: "#2A5EA8"), line: Color(hex: "#5D92D8"),
                         hilite: Color(hex: "#CFE3FF")),
    "rays": BackTheme(titleKey: "back.rays", deep: Color(hex: "#7A1220"),
                      mid: Color(hex: "#B32438"), line: Color(hex: "#E08B96"),
                      hilite: Color(hex: "#FFD9DE")),
    "dots": BackTheme(titleKey: "back.dots", deep: Color(hex: "#0D5A55"),
                      mid: Color(hex: "#128A80"), line: Color(hex: "#8FD8D0"),
                      hilite: Color(hex: "#DCFFFB")),
    "chevron": BackTheme(titleKey: "back.chevron", deep: Color(hex: "#3A2A0C"),
                         mid: Color(hex: "#6E5320"), line: Color(hex: "#C9A96A"),
                         hilite: Color(hex: "#F2E2B8")),
    "stars": BackTheme(titleKey: "back.stars", deep: Color(hex: "#111A3D"),
                       mid: Color(hex: "#26356E"), line: Color(hex: "#7C8BD6"),
                       hilite: Color(hex: "#E6ECFF")),
    "waves": BackTheme(titleKey: "back.waves", deep: Color(hex: "#0B3D35"),
                       mid: Color(hex: "#146B5A"), line: Color(hex: "#7FD6C2"),
                       hilite: Color(hex: "#E2FFF8")),
    "laurel": BackTheme(titleKey: "back.laurel", deep: Color(hex: "#1E3A16"),
                        mid: Color(hex: "#3F6B2A"), line: Color(hex: "#CBB865"),
                        hilite: Color(hex: "#F6EDBF")),
    "aurora": BackTheme(titleKey: "back.aurora", deep: Color(hex: "#0A2740"),
                        mid: Color(hex: "#135A63"), line: Color(hex: "#6FE0C2"),
                        hilite: Color(hex: "#E6FFF9")),
]
let backKeys = ["lattice", "rays", "dots", "chevron", "stars", "waves", "laurel", "aurora"]

/// 설정·별 클럽에서 쓰는 작은 탁자 미리보기.
struct TableSwatch: View {
    let key: String
    var body: some View {
        let theme = tableThemes[key] ?? tableThemes["green"]!
        Circle()
            .fill(RadialGradient(colors: [theme.top, theme.bottom],
                                 center: .top, startRadius: 1, endRadius: 18))
            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
    }
}

/// 설정·별 클럽에서 쓰는 작은 카드 뒷면 미리보기.
struct BackPreview: View {
    let key: String
    var body: some View {
        let theme = backThemes[key] ?? backThemes["lattice"]!
        Canvas { context, size in
            var ctx = context
            drawCardBack(&ctx, rect: CGRect(origin: .zero, size: size), style: key, theme: theme)
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

/// 게임별 세로 겹침·웨이스트 펼침.
struct GameStyle {
    let faceUpDY: CGFloat
    let faceDownDY: CGFloat
    let wasteFan: CGFloat
}

func style(for kind: GameKind) -> GameStyle {
    switch kind {
    case .klondike: return GameStyle(faceUpDY: 28, faceDownDY: 8, wasteFan: 20)
    case .freeCell: return GameStyle(faceUpDY: 28, faceDownDY: 28, wasteFan: 0)
    case .spider: return GameStyle(faceUpDY: 30, faceDownDY: 8, wasteFan: 0)
    case .pyramid, .triPeaks: return GameStyle(faceUpDY: 0, faceDownDY: 0, wasteFan: 0)
    case .golf: return GameStyle(faceUpDY: 24, faceDownDY: 0, wasteFan: 20)
    case .yukon: return GameStyle(faceUpDY: 28, faceDownDY: 8, wasteFan: 0)
    }
}

/// 카드 가운데 무늬 배치(가로 0=왼쪽, 1=오른쪽 / 세로 0=위, 1=아래).
let pips: [Int: [(CGFloat, CGFloat)]] = [
    1: [(0.5, 0.5)],
    2: [(0.5, 0.0), (0.5, 1.0)],
    3: [(0.5, 0.0), (0.5, 0.5), (0.5, 1.0)],
    4: [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)],
    5: [(0.0, 0.0), (1.0, 0.0), (0.5, 0.5), (0.0, 1.0), (1.0, 1.0)],
    6: [(0.0, 0.0), (1.0, 0.0), (0.0, 0.5), (1.0, 0.5), (0.0, 1.0), (1.0, 1.0)],
    7: [(0.0, 0.0), (1.0, 0.0), (0.0, 0.5), (0.5, 0.5), (1.0, 0.5), (0.0, 1.0), (1.0, 1.0)],
    8: [(0.0, 0.0), (1.0, 0.0), (0.5, 0.25), (0.0, 0.5), (1.0, 0.5), (0.5, 0.75),
        (0.0, 1.0), (1.0, 1.0)],
    9: [(0.0, 0.00), (1.0, 0.00), (0.0, 0.34), (1.0, 0.34), (0.5, 0.50),
        (0.0, 0.66), (1.0, 0.66), (0.0, 1.00), (1.0, 1.00)],
    10: [(0.0, 0.00), (1.0, 0.00), (0.5, 0.17), (0.0, 0.34), (1.0, 0.34),
         (0.0, 0.66), (1.0, 0.66), (0.5, 0.83), (0.0, 1.00), (1.0, 1.00)],
]

let pipSize: [Int: CGFloat] = [1: 40, 2: 28, 3: 28, 4: 22, 5: 22, 6: 22,
                               7: 16, 8: 16, 9: 14, 10: 14]
