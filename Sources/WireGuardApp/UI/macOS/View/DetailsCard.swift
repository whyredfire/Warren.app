// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Cocoa

/// A rounded group of rows, striped like the rows of a table.
class DetailsCard: NSView {
    static let cornerRadius: CGFloat = 6
    /// Puts the rows' text where a table puts its cells' text.
    static let textInset: CGFloat = 6

    private let stackView: NSStackView = {
        let stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 0
        return stackView
    }()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.masksToBounds = true
        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setRows(_ rows: [NSView]) {
        let colors = NSColor.alternatingContentBackgroundColors
        let stripes = rows.enumerated().map { index, row in StripeView(content: row, color: colors[index % colors.count]) }
        stackView.setViews(stripes, in: .top)
        for stripe in stripes {
            stripe.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }
    }
}

private class StripeView: NSView {
    let color: NSColor

    init(content: NSView, color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: DetailsCard.textInset),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -DetailsCard.textInset)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        // Views don't clip their drawing, so the dirty rectangle can reach over the rows around.
        bounds.intersection(dirtyRect).fill()
    }
}
