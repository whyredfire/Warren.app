// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Cocoa

/// A tunnel's place in the list, its priority, and its name.
class TunnelListRow: NSTableCellView {
    var tunnel: TunnelContainer? {
        didSet {
            nameLabel.stringValue = tunnel?.name ?? ""
            nameObservationToken = tunnel.map { tunnel in
                ObservationToken({ tunnel.name }) { [weak self] name in self?.nameLabel.stringValue = name }
            }
        }
    }

    var place = 1 {
        didSet { placeLabel.stringValue = "\(place)" }
    }

    let nameLabel = NSTextField(labelWithString: "")

    private let placeLabel: NSTextField = {
        let label = NSTextField(labelWithString: "1")
        label.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.alignment = .right
        return label
    }()

    private var nameObservationToken: ObservationToken?

    init() {
        super.init(frame: .zero)
        textField = nameLabel
        nameLabel.lineBreakMode = .byTruncatingTail
        let stackView = NSStackView(views: [placeLabel, nameLabel])
        stackView.spacing = 6
        placeLabel.widthAnchor.constraint(equalToConstant: 14).isActive = true
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder decoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// A tunnel's status, as a colored dot and a word.
class TunnelStatusCell: NSTableCellView {
    var tunnel: TunnelContainer? {
        didSet {
            update()
            statusObservationToken = tunnel.map { tunnel in
                ObservationToken({ tunnel.status }) { [weak self] _ in self?.update() }
            }
        }
    }

    private let statusImageView = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var statusObservationToken: ObservationToken?

    init() {
        super.init(frame: .zero)
        textField = statusLabel
        imageView = statusImageView
        statusLabel.lineBreakMode = .byTruncatingTail
        let stackView = NSStackView(views: [statusImageView, statusLabel])
        stackView.spacing = 4
        statusImageView.setContentHuggingPriority(.required, for: .horizontal)
        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder decoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func update() {
        guard let tunnel else { return }
        statusImageView.image = TunnelListRow.image(for: tunnel)
        statusLabel.stringValue = switch tunnel.status {
        case .inactive: tr("macTunnelsListStatusOff")
        case .activating: tr("tunnelStatusActivating")
        case .active: tr("tunnelStatusActive")
        case .deactivating: tr("tunnelStatusDeactivating")
        case .restarting: tr("tunnelStatusRestarting")
        }
    }
}

extension TunnelListRow {
    static func image(for tunnel: TunnelContainer?) -> NSImage? {
        guard let tunnel = tunnel else { return nil }
        switch tunnel.status {
        case .active, .restarting:
            return NSImage(named: NSImage.statusAvailableName)
        case .activating, .deactivating:
            return NSImage(named: NSImage.statusPartiallyAvailableName)
        case .inactive:
            return NSImage(named: NSImage.statusNoneName)
        }
    }
}
