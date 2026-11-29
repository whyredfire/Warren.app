// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Sparkle

/// Sparkle's standard updater, checking the feed in Info.plist.
@MainActor
final class AppUpdater: NSObject, SPUStandardUserDriverDelegate {
    static let shared = AppUpdater()

    private lazy var controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)

    func start() {
        _ = controller
    }

    /// Like "1.0.16 (1348)": the version, then the build that Sparkle compares.
    static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    @objc func checkForUpdates() {
        controller.checkForUpdates(nil)
    }

    /// Warren lives in the menu bar, so scheduled update prompts shouldn't steal focus.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
}
