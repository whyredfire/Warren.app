// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import SwiftUI

/// The About window, laid out like About This Mac, on the blurred desktop.
struct AboutView: View {
    private let info = Bundle.main.infoDictionary

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 128, height: 128)
            Text(info?["CFBundleName"] as? String ?? "Warren")
                .font(.system(size: 26, weight: .bold))
                .padding(.top, 10)
            Text(tr(format: "macSettingsVersion (%@)", AppUpdater.version))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            Text(tr(format: "macGoBackendVersion (%@)", info?["WireGuardGoVersion"] as? String ?? "?"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            Text(info?["NSHumanReadableCopyright"] as? String ?? "")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 28)
        }
        .padding(.top, 40)
        .padding(.bottom, 20)
        .frame(width: 280)
        .background(BehindWindowBlur().ignoresSafeArea())
    }
}

private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        // Blurred even while another app is active, like About This Mac.
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
