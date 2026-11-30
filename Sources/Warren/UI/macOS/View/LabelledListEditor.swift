// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Cocoa

/// Edits a list of entries, like allowed IPs or DNS servers, as a table as tall as its rows, with a label for each.
class LabelledListEditor: NSView {
    typealias Row = (entry: String, label: String)

    /// Called after each change with the rows that have a valid entry, trimmed.
    var onChange: (([Row]) -> Void)?

    private let entryPlaceholder: String
    private let labelPlaceholder: String
    private let isValid: (String) -> Bool
    /// Set when the label is required, like a host's address, rather than a note.
    private let isLabelValid: ((String) -> Bool)?
    private var rows = [Row]()

    private let tableView: NSTableView = {
        let tableView = NSTableView()
        for identifier in ["address", "label"] {
            tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier)))
        }
        tableView.tableColumns[1].title = tr("macEditAllowedIPsLabel")
        tableView.tableColumns[0].width = 200
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.allowsMultipleSelection = true
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.style = .fullWidth
        return tableView
    }()

    private let scrollView = ScrollPassingScrollView()
    private lazy var tableHeightConstraint = scrollView.heightAnchor.constraint(equalToConstant: 0)

    private let addRemoveControl = NSSegmentedControl(images: [NSImage(named: NSImage.addTemplateName)!, NSImage(named: NSImage.removeTemplateName)!],
                                                      trackingMode: .momentary, target: nil, action: nil)

    init(entryTitle: String, entryPlaceholder: String, labelTitle: String = tr("macEditAllowedIPsLabel"),
         labelPlaceholder: String = tr("tunnelEditPlaceholderTextOptional"), isLabelValid: ((String) -> Bool)? = nil,
         isValid: @escaping (String) -> Bool) {
        self.entryPlaceholder = entryPlaceholder
        self.labelPlaceholder = labelPlaceholder
        self.isValid = isValid
        self.isLabelValid = isLabelValid
        super.init(frame: .zero)
        tableView.tableColumns[0].title = entryTitle
        tableView.tableColumns[1].title = labelTitle

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = false
        scrollView.automaticallyAdjustsContentInsets = false
        // Rounded like the details' other groups.
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = DetailsCard.cornerRadius
        scrollView.layer?.masksToBounds = true
        tableView.dataSource = self
        tableView.delegate = self

        addRemoveControl.target = self
        addRemoveControl.action = #selector(addOrRemove)
        addRemoveControl.segmentStyle = .smallSquare
        addRemoveControl.setToolTip(tr("macEditAllowedIPsAdd"), forSegment: 0)
        addRemoveControl.setToolTip(tr("macEditAllowedIPsRemove"), forSegment: 1)

        let stackView = NSStackView(views: [scrollView, addRemoveControl])
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 6
        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.widthAnchor.constraint(equalTo: stackView.widthAnchor),
            tableHeightConstraint
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func load(_ rows: [Row]) {
        self.rows = rows
        tableView.reloadData()
        updateHeight()
    }

    private func updateHeight() {
        let headerHeight = tableView.headerView?.frame.height ?? 0
        let rowsHeight = rows.isEmpty ? 0 : tableView.rect(ofRow: rows.count - 1).maxY
        tableHeightConstraint.constant = headerHeight + rowsHeight
    }

    /// Leaves out the rows without a valid entry, or a required label, like a new row still empty.
    private func commit() {
        onChange?(rows.map { ($0.entry.trimmingCharacters(in: .whitespaces), $0.label.trimmingCharacters(in: .whitespaces)) }.filter { row in
            isValid(row.entry) && isLabelValid?(row.label) ?? true
        })
    }

    @objc private func addOrRemove() {
        if addRemoveControl.selectedSegment == 0 {
            // Ends the editing of a cell, which fails while its entry is invalid.
            guard window?.makeFirstResponder(nil) ?? true else { return }
            rows.append(("", ""))
            let row = rows.count - 1
            tableView.insertRows(at: IndexSet(integer: row))
            updateHeight()
            tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            tableView.editColumn(0, row: row, with: nil, select: true)
        } else {
            // Even with an invalid entry, which commit() leaves out, so that its row can be removed.
            window?.endEditing(for: nil)
            let selected = tableView.selectedRowIndexes
            guard !selected.isEmpty else { return }
            rows = rows.enumerated().filter { !selected.contains($0.offset) }.map(\.element)
            tableView.removeRows(at: selected)
            updateHeight()
            commit()
        }
    }
}

extension LabelledListEditor: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        return rows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let isAddress = tableColumn?.identifier.rawValue == "address"
        let cellView: TextCell = tableView.dequeueReusableCell()
        let cell = cellView.field
        cell.isEditable = true
        cell.isBordered = false
        cell.drawsBackground = false
        cell.lineBreakMode = .byTruncatingTail
        cell.delegate = self
        cell.font = isAddress || isLabelValid != nil ? .monospacedSystemFont(ofSize: 0, weight: .regular) : .systemFont(ofSize: 0)
        cell.placeholderString = isAddress ? entryPlaceholder : labelPlaceholder
        cell.stringValue = isAddress ? rows[row].entry : rows[row].label
        return cellView
    }
}

extension LabelledListEditor: NSTextFieldDelegate {
    func control(_ control: NSControl, textShouldEndEditing fieldEditor: NSText) -> Bool {
        guard let isValid = tableView.column(for: control) == 0 ? isValid : isLabelValid else { return true }
        let entry = fieldEditor.string.trimmingCharacters(in: .whitespaces)
        if entry.isEmpty || isValid(entry) {
            return true
        }
        NSSound.beep()
        return false
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        let row = tableView.row(for: field)
        guard rows.indices.contains(row) else { return }
        if tableView.column(for: field) == 0 {
            rows[row].entry = field.stringValue
        } else {
            rows[row].label = field.stringValue
        }
        commit()
    }
}

/// A text field centered in its row.
private class TextCell: NSTableCellView {
    let field = NSTextField()

    init() {
        super.init(frame: .zero)
        addSubview(field)
        textField = field
        field.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            field.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Leaves the scrolling to the tunnel details, since it shows all its rows.
private class ScrollPassingScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        nextResponder?.scrollWheel(with: event)
    }
}

