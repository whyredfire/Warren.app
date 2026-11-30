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
    var areHostsEnabled = TunnelsManager.areHostsEnabled

    var helperStatus = HelperStatus.notInstalled
    var isChangingHelper = false
    var helperError: String?

    enum HelperStatus {
        case running, notRunning, notInstalled
    }

    private var tunnelsManager: TunnelsManager? {
        (NSApp.delegate as? AppDelegate)?.tunnelsManager
    }

    func refresh() {
        launchesAtLogin = LaunchAtLogin.isEnabled
        checksForUpdates = AppUpdater.shared.automaticallyChecks
        refreshHelperStatus()
    }

    private func refreshHelperStatus() {
        guard let tunnelsManager else { return }
        helperStatus = tunnelsManager.isHelperConnected ? .running : tunnelsManager.isHelperInstalled ? .notRunning : .notInstalled
    }

    /// Runs `change`, then waits for the app to connect to the helper, or lose it, before showing its status.
    func changeHelper(expectingConnection: Bool, _ change: @escaping (TunnelsManager) async throws -> Void) {
        guard let tunnelsManager, !isChangingHelper else { return }
        isChangingHelper = true
        helperError = nil
        Task {
            do {
                try await change(tunnelsManager)
                for _ in 0..<20 where tunnelsManager.isHelperConnected != expectingConnection {
                    try await Task.sleep(for: .milliseconds(500))
                }
            } catch HelperInstallerError.cancelled {
            } catch {
                helperError = error.localizedDescription
            }
            isChangingHelper = false
            refreshHelperStatus()
        }
    }
}

struct SettingsView: View {
    private let state: SettingsState = {
        let state = SettingsState()
        state.refresh()
        return state
    }()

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

            Section {
                Toggle(tr("macSettingsHosts"), isOn: Binding(get: { state.areHostsEnabled }, set: { enabled in
                    state.areHostsEnabled = enabled
                    (NSApp.delegate as? AppDelegate)?.tunnelsManager?.setHostsEnabled(enabled)
                }))
            } footer: {
                Text(tr("macSettingsHostsFooter")).foregroundStyle(.secondary)
            }

            Section {
                LabeledContent(tr("macSettingsHelperStatus")) {
                    if state.isChangingHelper {
                        ProgressView().controlSize(.small)
                    } else {
                        HStack {
                            switch state.helperStatus {
                            case .running: Text(tr("macSettingsHelperRunning"))
                            case .notRunning: Text(tr("macSettingsHelperNotRunning"))
                            case .notInstalled: Text(tr("macSettingsHelperNotInstalled"))
                            }
                            Button(tr(state.helperStatus == .notInstalled ? "macSettingsHelperInstall" : "macSettingsHelperReinstall")) {
                                state.changeHelper(expectingConnection: true) { try await $0.reinstallHelper() }
                            }
                            if state.helperStatus != .notInstalled {
                                Button(tr("macSettingsHelperUninstall")) {
                                    state.changeHelper(expectingConnection: false) { try await $0.uninstallHelper() }
                                }
                            }
                        }
                    }
                }
                if let error = state.helperError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
            } header: {
                Text(tr("macSettingsHelper"))
            } footer: {
                Text(tr("macSettingsHelperFooter")).foregroundStyle(.secondary)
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
