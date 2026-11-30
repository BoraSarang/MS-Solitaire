// MSolitaireApp.swift — 앱 진입점·메뉴·단축키.

import SwiftUI
import AppKit
import MSolitaireKit

@main
struct MSolitaireApp: App {
    @StateObject private var controller: GameController
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
        let args = CommandLine.arguments
        if args.contains("--selftest") {
            let code = MainActor.assumeIsolated { SelfTest.run() }
            exit(code)
        }
        if let index = args.firstIndex(of: "--shots") {
            let dir = index + 1 < args.count ? args[index + 1] : NSTemporaryDirectory()
            let code = MainActor.assumeIsolated { SelfTest.shots(dir) }
            exit(code)
        }
        if args.contains("--bench") {
            let code = MainActor.assumeIsolated { SelfTest.bench() }
            exit(code)
        }
        if args.contains("--audit-collections") || args.contains("--audit-probe")
            || args.contains("--audit-puzzles") || args.contains("--audit-goals")
            || args.contains("--solve-one") || args.contains("--print-deal")
            || args.contains("--scan") || args.contains("--layout-scan")
            || args.contains("--list-challenges") {
            exit(CollectionAudit.run(args))
        }
        _controller = StateObject(wrappedValue: GameController())
    }

    var body: some Scene {
        WindowGroup(L("app.title")) {
            RootView(controller: controller)
                .onAppear { appDelegate.controller = controller }
        }
        .defaultSize(width: Metrics.windowW, height: Metrics.windowH)
        .windowResizability(.contentMinSize)
        .commands { GameCommands(controller: controller) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var controller: GameController?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.saveNow()
    }
}

struct GameCommands: Commands {
    @ObservedObject var controller: GameController

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(L("menu.new")) { controller.requestNewGame() }
                .keyboardShortcut("n", modifiers: .command)
        }

        CommandGroup(replacing: .undoRedo) {
            Button(L("menu.undo")) { controller.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!controller.canUndo)
        }

        CommandMenu(L("menu.game")) {
            Button(L("menu.restart")) { controller.requestRestart() }
                .keyboardShortcut("r", modifiers: .command)

            Button(L("menu.hint")) { controller.showHint() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(controller.status != .playing)

            Divider()

            ForEach(Array(GameKind.allCases.enumerated()), id: \.element) { index, kind in
                Button("\(L(kind.titleKey)) · \(L(DifficultyScale.titleKey(controller.difficultyTier(for: kind))))") {
                    controller.requestNewGame(kind: kind)
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }

            if controller.difficultyVariants.count > 1 {
                Menu(L("menu.difficulty")) {
                    ForEach(controller.difficultyVariants) { variant in
                        Button {
                            controller.requestNewGame(kind: variant.kind, options: variant.options)
                        } label: {
                            let title = "\(L(variant.titleKey)) · \(L(DifficultyScale.titleKey(variant.tier)))"
                            Text(controller.isCurrentVariant(variant) ? "✓ \(title)" : title)
                        }
                    }
                }
            }

            Divider()

            Button(L("menu.stats")) { controller.showStats = true }
                .keyboardShortcut("t", modifiers: .command)
            Button(L("menu.daily")) { controller.showDaily = true }
                .keyboardShortcut("d", modifiers: .command)
            Button(L("menu.starclub")) { controller.showStarClub = true }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button(L("menu.collections")) { controller.showCollections = true }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Button(L("menu.adventure")) { controller.openJourney(.weekly) }
                .keyboardShortcut("j", modifiers: .command)
            Button(L("menu.settings")) { controller.showSettings = true }
                .keyboardShortcut(",", modifiers: .command)
            Button(L("menu.help")) { controller.showHelp = true }
        }
    }
}
