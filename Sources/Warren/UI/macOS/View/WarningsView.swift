// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Cocoa

/// A configuration's warnings, a line each beside a warning sign, on a yellow tint. Hidden when there are none.
class WarningsView: NSBox {
    private let stackView: NSStackView = {
        let stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 6
        stackView.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        return stackView
    }()

    init() {
        super.init(frame: .zero)
        boxType = .custom
        titlePosition = .noTitle
        borderWidth = 0
        cornerRadius = DetailsCard.cornerRadius
        fillColor = NSColor.systemYellow.withAlphaComponent(0.15)
        contentViewMargins = .zero
        contentView = stackView
        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ warnings: [ConfigurationWarning]) {
        isHidden = warnings.isEmpty
        stackView.setViews(warnings.map(Self.row), in: .top)
        for row in stackView.views {
            row.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -16).isActive = true
        }
    }

    private static func row(for warning: ConfigurationWarning) -> NSView {
        let icon = NSImageView(image: NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)!)
        icon.contentTintColor = .systemYellow
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let label = NSTextField(wrappingLabelWithString: warning.message)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [icon, label])
        row.alignment = .firstBaseline
        row.spacing = 6
        return row
    }
}
