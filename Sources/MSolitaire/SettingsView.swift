// SettingsView.swift — 게임 난이도·모양·언어·데이터.

import SwiftUI
import MSolitaireKit
import AppKit

struct SettingsView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            section(L("settings.game")) {
                row(L("settings.klondike.draw")) {
                    HStack(spacing: 10) {
                        DifficultyBadge(tier: GameDifficulty.tier(
                            for: .klondike,
                            options: GameOptions(klondikeDraw: controller.settings.klondikeDraw,
                                                 spiderSuits: controller.settings.spiderSuits)),
                            compact: true)
                        Picker("", selection: $controller.settings.klondikeDraw) {
                            Text(L("settings.klondike.one")).tag(1)
                            Text(L("settings.klondike.three")).tag(3)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 240)
                    }
                }
                row(L("settings.spider.suits")) {
                    HStack(spacing: 10) {
                        DifficultyBadge(tier: GameDifficulty.tier(
                            for: .spider,
                            options: GameOptions(klondikeDraw: controller.settings.klondikeDraw,
                                                 spiderSuits: controller.settings.spiderSuits)),
                            compact: true)
                        Picker("", selection: $controller.settings.spiderSuits) {
                            Text(L("settings.suit.one")).tag(1)
                            Text(L("settings.suit.two")).tag(2)
                            Text(L("settings.suit.four")).tag(4)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 240)
                    }
                }
                Text(L("settings.note"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            section(L("settings.play")) {
                row(L("settings.automove")) {
                    Toggle("", isOn: $controller.settings.autoMoveEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .frame(width: 60)
                }
                row(L("settings.autofinish")) {
                    Toggle("", isOn: $controller.settings.autoFinishEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .frame(width: 60)
                }
                Text(L("settings.play.note"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            section(L("settings.appearance")) {
                row(L("settings.table")) {
                    HStack(spacing: 8) {
                        TableSwatch(key: controller.settings.table)
                            .frame(width: 16, height: 16)
                        Picker("", selection: $controller.settings.table) {
                            ForEach(controller.tableOptions, id: \.self) { key in
                                Text(L(tableThemes[key]?.titleKey ?? key)).tag(key)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(width: 190)
                    }
                }
                row(L("settings.cardback")) {
                    HStack(spacing: 8) {
                        BackPreview(key: controller.settings.back)
                            .frame(width: 20, height: 28)
                        Picker("", selection: $controller.settings.back) {
                            ForEach(controller.backOptions, id: \.self) { key in
                                Text(L(backThemes[key]?.titleKey ?? key)).tag(key)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(width: 190)
                    }
                }
                Text(L("settings.appearance.note"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            section(L("settings.language")) {
                row(L("settings.language")) {
                    Picker("", selection: $controller.settings.language) {
                        ForEach(LanguageSetting.allCases) { language in
                            Text(L(language.titleKey)).tag(language)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 300)
                }
            }

            section(L("settings.sound")) {
                row(L("settings.sound.effects")) {
                    Toggle("", isOn: $controller.settings.soundEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .frame(width: 60)
                }
            }

            section(L("settings.data")) {
                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser
                            .appendingPathComponent("Library/Application Support/MS-Solitaire"))
                    } label: {
                        Label(L("settings.openfolder"), systemImage: "folder")
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label(L("settings.reset.progress"), systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                }
                Text(L("settings.about"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .alert(L("confirm.reset.progress.title"), isPresented: $showResetConfirm) {
            Button(L("action.cancel"), role: .cancel) {}
            Button(L("action.reset"), role: .destructive) {
                controller.resetProgress()
            }
        } message: {
            Text(L("confirm.reset.progress.body"))
        }
    }

    private var header: some View {
        HStack {
            Text(L("settings.title"))
                .font(.system(size: 20, weight: .bold))
            Spacer()
            Button {
                dismiss()
            } label: {
                Text(L("action.done"))
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    private func section<Content: View>(_ title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func row<Content: View>(_ title: String,
                                    @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
            Spacer()
            content()
        }
    }
}
