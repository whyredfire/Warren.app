// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Cocoa
import UniformTypeIdentifiers

@MainActor
protocol TunnelsListTableViewControllerDelegate: AnyObject {
    func tunnelsSelected(tunnelIndices: [Int])
    func tunnelsListEmpty()
}

class TunnelsListTableViewController: NSViewController {

    let tunnelsManager: TunnelsManager
    weak var delegate: TunnelsListTableViewControllerDelegate?
    var isRemovingTunnelsFromWithinTheApp = false

    /// The tunnels in priority order, each with its place, name and status.
    let tableView: NSTableView = {
        let tableView = NSTableView()
        let tunnelColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tunnel"))
        tunnelColumn.title = tr("macTunnelsListTunnelColumn")
        let statusColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("status"))
        statusColumn.title = tr("macTunnelsListStatusColumn")
        statusColumn.width = 84
        tableView.addTableColumn(tunnelColumn)
        tableView.addTableColumn(statusColumn)
        tableView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        tableView.style = .fullWidth
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        return tableView
    }()

    /// Adding, from a menu, and removing, below the table like the tunnel details' tables.
    private let editControl: NSSegmentedControl = {
        let control = NSSegmentedControl(images: [NSImage(named: NSImage.addTemplateName)!, NSImage(named: NSImage.removeTemplateName)!],
                                         trackingMode: .momentary, target: nil, action: #selector(editControlClicked(_:)))
        control.segmentStyle = .smallSquare
        control.setToolTip(tr("macMenuAddEmptyTunnel"), forSegment: 0)
        control.setToolTip(tr("macMenuDeleteSelected"), forSegment: 1)
        return control
    }()

    /// Moving the selection up, to a higher priority, or down.
    private let moveControl: NSSegmentedControl = {
        let symbol = { (name: String) in NSImage(systemSymbolName: name, accessibilityDescription: nil)! }
        let control = NSSegmentedControl(images: [symbol("chevron.up"), symbol("chevron.down")],
                                         trackingMode: .momentary, target: nil, action: #selector(moveControlClicked(_:)))
        control.segmentStyle = .smallSquare
        control.setToolTip(tr("macToolTipMoveTunnelUp"), forSegment: 0)
        control.setToolTip(tr("macToolTipMoveTunnelDown"), forSegment: 1)
        return control
    }()

    private lazy var addMenu: NSMenu = {
        let menu = NSMenu()
        menu.items = [
            NSMenuItem(title: tr("macMenuAddEmptyTunnel"), action: #selector(handleAddEmptyTunnelAction), keyEquivalent: ""),
            NSMenuItem(title: tr("macMenuImportTunnels"), action: #selector(handleImportTunnelAction), keyEquivalent: "")
        ]
        menu.items.forEach { $0.target = self }
        return menu
    }()

    init(tunnelsManager: TunnelsManager) {
        self.tunnelsManager = tunnelsManager
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        tableView.dataSource = self
        tableView.delegate = self

        tableView.doubleAction = #selector(listDoubleClicked(sender:))
        let contextMenu = NSMenu()
        contextMenu.items = [
            NSMenuItem(title: tr("macMenuDuplicateTunnel"), action: #selector(handleDuplicateTunnelAction), keyEquivalent: ""),
            NSMenuItem(title: tr("macMenuExportTunnel"), action: #selector(handleExportTunnelAction), keyEquivalent: "")
        ]
        contextMenu.items.forEach { $0.target = self }
        tableView.menu = contextMenu

        let isSelected = selectTunnelInOperation() || selectTunnel(at: 0)
        if !isSelected {
            delegate?.tunnelsListEmpty()
        }
        tableView.allowsEmptySelection = false

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        // Rounded like the tables in the tunnel details.
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = DetailsCard.cornerRadius
        scrollView.layer?.masksToBounds = true

        editControl.target = self
        moveControl.target = self
        let controls = NSStackView()
        controls.setViews([editControl], in: .leading)
        controls.setViews([moveControl], in: .trailing)

        let containerView = NSView()
        for subview in [scrollView, controls] {
            containerView.addSubview(subview)
            subview.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: containerView.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            controls.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 6),
            controls.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            controls.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            controls.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
            containerView.widthAnchor.constraint(equalToConstant: 220),
            containerView.heightAnchor.constraint(greaterThanOrEqualToConstant: 120)
        ])
        updateMoveButtons()

        view = containerView
    }

    override func viewWillAppear() {
        selectTunnelInOperation()
    }

    @discardableResult
    func selectTunnelInOperation() -> Bool {
        if let currentTunnel = tunnelsManager.tunnelsInOperation().first, let indexToSelect = tunnelsManager.index(of: currentTunnel) {
            return selectTunnel(at: indexToSelect)
        }
        return false
    }

    @objc func handleAddEmptyTunnelAction() {
        let tunnelEditVC = TunnelEditViewController(tunnelsManager: tunnelsManager, tunnel: nil)
        tunnelEditVC.delegate = self
        presentAsSheet(tunnelEditVC)
    }

    @objc func handleImportTunnelAction() {
        ImportPanelPresenter.presentImportPanel(tunnelsManager: tunnelsManager, sourceVC: self)
    }

    @objc func handleRemoveTunnelAction() {
        guard let window = view.window else { return }

        let selectedTunnelIndices = tableView.selectedRowIndexes.sorted().filter { $0 >= 0 && $0 < tunnelsManager.numberOfTunnels() }
        guard !selectedTunnelIndices.isEmpty else { return }
        var nextSelection = selectedTunnelIndices.last! + 1
        if nextSelection >= tunnelsManager.numberOfTunnels() {
            nextSelection = max(selectedTunnelIndices.first! - 1, 0)
        }

        let alert = DeleteTunnelsConfirmationAlert()
        if selectedTunnelIndices.count == 1 {
            let firstSelectedTunnel = tunnelsManager.tunnel(at: selectedTunnelIndices.first!)
            alert.messageText = tr(format: "macDeleteTunnelConfirmationAlertMessage (%@)", firstSelectedTunnel.name)
        } else {
            alert.messageText = tr(format: "macDeleteMultipleTunnelsConfirmationAlertMessage (%d)", selectedTunnelIndices.count)
        }
        alert.informativeText = tr("macDeleteTunnelConfirmationAlertInfo")
        alert.onDeleteClicked = { [weak self] completion in
            guard let self = self else { return }
            self.selectTunnel(at: nextSelection)
            let selectedTunnels = selectedTunnelIndices.map { self.tunnelsManager.tunnel(at: $0) }
            self.isRemovingTunnelsFromWithinTheApp = true
            self.tunnelsManager.removeMultiple(tunnels: selectedTunnels) { [weak self] error in
                guard let self = self else { return }
                self.isRemovingTunnelsFromWithinTheApp = false
                defer { completion() }
                if let error = error {
                    ErrorPresenter.showErrorAlert(error: error, from: self)
                    return
                }
             }
        }
        alert.beginSheetModal(for: window)
    }

    @objc func handleMoveUpAction() {
        moveSelectedTunnels(by: -1)
    }

    @objc func handleMoveDownAction() {
        moveSelectedTunnels(by: 1)
    }

    private func moveSelectedTunnels(by offset: Int) {
        if let error = tunnelsManager.moveTunnels(at: tableView.selectedRowIndexes, by: offset) {
            ErrorPresenter.showErrorAlert(error: error, from: self)
        }
        tableView.scrollRowToVisible(tableView.selectedRow)
        updateMoveButtons()
    }

    private func updateMoveButtons() {
        let selected = tableView.selectedRowIndexes
        editControl.setEnabled(!selected.isEmpty, forSegment: 1)
        moveControl.setEnabled(tunnelsManager.canMoveTunnels(at: selected, by: -1), forSegment: 0)
        moveControl.setEnabled(tunnelsManager.canMoveTunnels(at: selected, by: 1), forSegment: 1)
        // The places change as tunnels move, come and go.
        tableView.enumerateAvailableRowViews { rowView, row in
            (rowView.view(atColumn: 0) as? TunnelListRow)?.place = row + 1
        }
    }

    @objc private func editControlClicked(_ sender: NSSegmentedControl) {
        if sender.selectedSegment == 0 {
            addMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
        } else {
            handleRemoveTunnelAction()
        }
    }

    @objc private func moveControlClicked(_ sender: NSSegmentedControl) {
        moveSelectedTunnels(by: sender.selectedSegment == 0 ? -1 : 1)
    }

    @objc func handleViewLogAction() {
        let logVC = LogViewController(tunnelsManager: tunnelsManager)
        self.presentAsSheet(logVC)
    }

    @objc func handleExportTunnelsAction() {
        PrivateDataConfirmation.confirmAccess(to: tr("macExportPrivateData")) { [weak self] in
            guard let self, let window = self.view.window else { return }
            let savePanel = NSSavePanel()
            savePanel.allowedContentTypes = [.zip]
            savePanel.prompt = tr("macSheetButtonExportZip")
            savePanel.nameFieldLabel = tr("macNameFieldExportZip")
            savePanel.nameFieldStringValue = "wireguard-export.zip"
            Task {
                guard await savePanel.beginSheetModal(for: window) == .OK, let destinationURL = savePanel.url else { return }
                let tunnelConfigurations = self.tunnelsManager.mapTunnels { $0.tunnelConfiguration }.compactMap { $0 }
                guard !tunnelConfigurations.isEmpty else {
                    ErrorPresenter.showErrorAlert(error: ZipExporterError.noTunnelsToExport, from: self)
                    return
                }
                do throws(ZipArchiveError) {
                    try await ZipExporter.exportConfigFiles(tunnelConfigurations: tunnelConfigurations, to: destinationURL)
                } catch {
                    ErrorPresenter.showErrorAlert(error: error, from: self)
                }
            }
        }
    }

    /// The tunnel a right-click menu is for, or else the only one selected.
    private var actionTunnel: TunnelContainer? {
        let row = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRowIndexes.count == 1 ? tableView.selectedRow : -1
        return row >= 0 && row < tunnelsManager.numberOfTunnels() ? tunnelsManager.tunnel(at: row) : nil
    }

    @objc func handleDuplicateTunnelAction() {
        guard let tunnel = actionTunnel, let configuration = tunnel.tunnelConfiguration else { return }
        let base = tr(format: "macDuplicateTunnelName (%@)", tunnel.name)
        var name = base
        for number in 2... where tunnelsManager.tunnel(named: name) != nil {
            name = "\(base) \(number)"
        }
        let copy = TunnelConfiguration(name: name, interface: configuration.interface, peers: configuration.peers)
        tunnelsManager.add(tunnelConfiguration: copy, isSplitDNSEnabled: tunnel.isSplitDNSEnabled) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let added):
                if let index = self.tunnelsManager.index(of: added) {
                    self.selectTunnel(at: index)
                }
            case .failure(let error):
                ErrorPresenter.showErrorAlert(error: error, from: self)
            }
        }
    }

    @objc func handleExportTunnelAction() {
        guard let tunnel = actionTunnel, let configuration = tunnel.tunnelConfiguration else { return }
        PrivateDataConfirmation.confirmAccess(to: tr("macExportPrivateData")) { [weak self] in
            guard let self, let window = self.view.window else { return }
            let savePanel = NSSavePanel()
            savePanel.allowedContentTypes = [UTType(filenameExtension: "conf") ?? .plainText]
            savePanel.prompt = tr("macSheetButtonExportZip")
            savePanel.nameFieldLabel = tr("macNameFieldExportTunnel")
            savePanel.nameFieldStringValue = "\(tunnel.name).conf"
            Task {
                guard await savePanel.beginSheetModal(for: window) == .OK, let destinationURL = savePanel.url else { return }
                do {
                    try configuration.asWgQuickConfig().write(to: destinationURL, atomically: true, encoding: .utf8)
                } catch {
                    ErrorPresenter.showErrorAlert(title: tr("alertUnableToExportTunnelTitle"), message: error.localizedDescription, from: self)
                }
            }
        }
    }

    @objc func listDoubleClicked(sender: AnyObject) {
        let tunnelIndex = tableView.clickedRow
        guard tunnelIndex >= 0 && tunnelIndex < tunnelsManager.numberOfTunnels() else { return }
        let tunnel = tunnelsManager.tunnel(at: tunnelIndex)
        if tunnel.status == .inactive {
            tunnelsManager.startActivation(of: tunnel)
        } else if tunnel.status == .active {
            tunnelsManager.startDeactivation(of: tunnel)
        }
    }

    @discardableResult
    private func selectTunnel(at index: Int) -> Bool {
        if index < tunnelsManager.numberOfTunnels() {
            tableView.scrollRowToVisible(index)
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            return true
        }
        return false
    }
}

extension TunnelsListTableViewController: TunnelEditViewControllerDelegate {
    func tunnelSaved(tunnel: TunnelContainer) {
        if let tunnelIndex = tunnelsManager.index(of: tunnel), tunnelIndex >= 0 {
            self.selectTunnel(at: tunnelIndex)
        }
    }

    func tunnelEditingCancelled() {
        // Nothing to do
    }
}

extension TunnelsListTableViewController {
    func tunnelAdded(at index: Int) {
        tableView.insertRows(at: IndexSet(integer: index), withAnimation: .slideLeft)
        if tunnelsManager.numberOfTunnels() == 1 {
            selectTunnel(at: 0)
        }
        updateMoveButtons()
        if !NSApp.isActive {
            // macOS's VPN prompt might have caused us to lose focus
            NSApp.activate()
        }
    }

    func tunnelModified(at index: Int) {
        tableView.reloadData(forRowIndexes: IndexSet(integer: index), columnIndexes: IndexSet(integer: 0))
    }

    func tunnelMoved(from oldIndex: Int, to newIndex: Int) {
        tableView.moveRow(at: oldIndex, to: newIndex)
        updateMoveButtons()
    }

    func tunnelRemoved(at index: Int) {
        let selectedIndices = tableView.selectedRowIndexes
        let isSingleSelectedTunnelBeingRemoved = selectedIndices.contains(index) && selectedIndices.count == 1
        tableView.removeRows(at: IndexSet(integer: index), withAnimation: .slideLeft)
        if tunnelsManager.numberOfTunnels() == 0 {
            delegate?.tunnelsListEmpty()
        } else if !isRemovingTunnelsFromWithinTheApp && isSingleSelectedTunnelBeingRemoved {
            let newSelection = min(index, tunnelsManager.numberOfTunnels() - 1)
            tableView.selectRowIndexes(IndexSet(integer: newSelection), byExtendingSelection: false)
        }
        updateMoveButtons()
    }
}

extension TunnelsListTableViewController: NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int {
        return tunnelsManager.numberOfTunnels()
    }

}


extension TunnelsListTableViewController: NSTableViewDelegate {
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let tunnel = tunnelsManager.tunnel(at: row)
        if tableColumn?.identifier.rawValue == "status" {
            let cell: TunnelStatusCell = tableView.dequeueReusableCell()
            cell.tunnel = tunnel
            return cell
        }
        let cell: TunnelListRow = tableView.dequeueReusableCell()
        cell.tunnel = tunnel
        cell.place = row + 1
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateMoveButtons()
        let selectedTunnelIndices = tableView.selectedRowIndexes.sorted()
        if !selectedTunnelIndices.isEmpty {
            delegate?.tunnelsSelected(tunnelIndices: tableView.selectedRowIndexes.sorted())
        }
    }
}

extension TunnelsListTableViewController {
    override func keyDown(with event: NSEvent) {
        if event.specialKey == .delete {
            handleRemoveTunnelAction()
        }
    }
}

extension TunnelsListTableViewController: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(TunnelsListTableViewController.handleRemoveTunnelAction) {
            return !tableView.selectedRowIndexes.isEmpty
        }
        if menuItem.action == #selector(TunnelsListTableViewController.handleDuplicateTunnelAction)
            || menuItem.action == #selector(TunnelsListTableViewController.handleExportTunnelAction) {
            return actionTunnel != nil
        }
        return true
    }
}
