// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import SwiftUI

/// What the window shows. Not @State, whose macro the Command Line Tools don't ship.
@MainActor @Observable
private final class SettingsState {
    var launchesAtLogin = LaunchAtLogin.isEnabled
    var checksForUpdates = AppUpdater.shared.automaticallyChecks
    var showsDockIcon = AppDelegate.showsDockIcon
    var showsMenuBarIcon = AppDelegate.showsMenuBarIcon

    func refresh() {
        launchesAtLogin = LaunchAtLogin.isEnabled
        checksForUpdates = AppUpdater.shared.automaticallyChecks
    }
}

struct SettingsView: View {
    private let state = SettingsState()

    var body: some View {
        Form {
            Section {
                Toggle(tr("macSettingsLaunchAtLogin"), isOn: Binding(get: { state.launchesAtLogin }, set: { enabled in
                    LaunchAtLogin.setEnabled(enabled)
                    // Reads it back, since turning it on can fail or need approval in System Settings.
                    state.launchesAtLogin = LaunchAtLogin.isEnabled
                }))
            } footer: {
                Text(tr("macSettingsLaunchAtLoginFooter")).foregroundStyle(.secondary)
            }

            Section {
                Toggle(tr("macSettingsShowInMenuBar"), isOn: Binding(get: { state.showsMenuBarIcon }, set: { shown in
                    state.showsMenuBarIcon = shown
                    (NSApp.delegate as? AppDelegate)?.setShowsMenuBarIcon(shown)
                }))
                Toggle(tr("macSettingsShowInDock"), isOn: Binding(get: { state.showsDockIcon }, set: { shown in
                    state.showsDockIcon = shown
                    (NSApp.delegate as? AppDelegate)?.setShowsDockIcon(shown)
                }))
            } footer: {
                Text(tr("macSettingsShowInDockFooter")).foregroundStyle(.secondary)
            }

            Section(tr("macSettingsUpdates")) {
                Toggle(tr("macSettingsCheckForUpdatesAutomatically"), isOn: Binding(get: { state.checksForUpdates }, set: { enabled in
                    AppUpdater.shared.automaticallyChecks = enabled
                    state.checksForUpdates = enabled
                }))
                LabeledContent(tr(format: "macSettingsVersion (%@)", AppUpdater.version)) {
                    Button(tr("macMenuCheckForUpdates")) { AppUpdater.shared.checkForUpdates() }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 440)
        // Either can change elsewhere, like in System Settings, while the window stays open.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in state.refresh() }
    }
}
