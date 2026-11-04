// swift-tools-version: 6.0
// MS-Solitaire — Microsoft Solitaire Collection과 같은 규칙의 5게임.
// MSolitaireKit: 창 없이 검증 가능한 규칙 엔진 / MSolitaire: SwiftUI 앱.
import PackageDescription

let package = Package(
    name: "MS-Solitaire",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MSolitaireKit", targets: ["MSolitaireKit"]),
        .executable(name: "MS-Solitaire", targets: ["MSolitaire"]),
    ],
    targets: [
        .target(
            name: "MSolitaireKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "MSolitaire",
            dependencies: ["MSolitaireKit"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MSolitaireKitTests",
            dependencies: ["MSolitaireKit"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
