// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Cocoa

/// Shows a tunnel as groups of rows: the interface, and each peer with a table of its allowed IPs.
class TunnelDetailTableViewController: NSViewController {

    static let interfaceFields: [TunnelViewModel.InterfaceField] = [
        .name, .status, .publicKey, .addresses,
        .listenPort, .mtu
    ]

    static let peerFields: [TunnelViewModel.PeerField] = [
        .publicKey, .preSharedKey, .endpoint, .persistentKeepAlive,
        .rxBytes, .txBytes, .lastHandshakeTime
    ]

    private let contentStackView: NSStackView = {
        let stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 6
        return stackView
    }()

    lazy var editButton: NSButton = {
        let button = NSButton(title: tr("macButtonEdit"), target: self, action: #selector(handleEditTunnelAction))
        button.bezelStyle = .glass
        button.controlSize = .large
        button.toolTip = tr("macToolTipEditTunnel")
        return button
    }()

    private lazy var statusSwitch: NSSwitch = {
        let statusSwitch = NSSwitch()
        statusSwitch.toolTip = tr("macToolTipToggleStatus")
        statusSwitch.target = self
        statusSwitch.action = #selector(statusClicked)
        return statusSwitch
    }()

    lazy var settingsButton: NSButton = {
        let image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: tr("macButtonSettings"))!
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .regular))!
        let button = NSButton(image: image, target: NSApp.delegate, action: #selector(AppDelegate.showSettings))
        button.bezelStyle = .glass
        button.controlSize = .large
        button.toolTip = tr("macButtonSettings")
        return button
    }()

    private let titleLabel: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    private let subtitleLabel: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    let box: NSBox = {
        let box = NSBox()
        box.titlePosition = .noTitle
        box.fillColor = .unemphasizedSelectedContentBackgroundColor
        return box
    }()

    let tunnelsManager: TunnelsManager
    let tunnel: TunnelContainer

    private var tunnelViewModel: TunnelViewModel

    private let interfaceCard = DetailsCard()
    private var interfaceValueRows = [TunnelViewModel.InterfaceField: EditableKeyValueRow]()
    private var statusObservationTokens = [ObservationToken]()
    private var peerCards = [DetailsCard]()
    private var peerValueRows = [[TunnelViewModel.PeerField: EditableKeyValueRow]]()
    private var dnsEditor: LabelledListEditor?
    private var hostsEditor: LabelledListEditor?
    private var hostsObserver: NSObjectProtocol?
    private let warningsView = WarningsView()
    private let onDemandStack: NSStackView = {
        let stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 6
        return stackView
    }()
    private var authorizationObserver: NSObjectProtocol?
    private var allowedIPsEditors = [PublicKey: LabelledListEditor]()

    private var statusObservationToken: ObservationToken?
    private var toggleStatusObservationToken: ObservationToken?
    private var tunnelEditVC: TunnelEditViewController?
    private var reloadRuntimeConfigurationTask: Task<Void, Never>?

    init(tunnelsManager: TunnelsManager, tunnel: TunnelContainer) {
        self.tunnelsManager = tunnelsManager
        self.tunnel = tunnel
        tunnelViewModel = TunnelViewModel(tunnelConfiguration: tunnel.tunnelConfiguration)
        super.init(nibName: nil, bundle: nil)
        authorizationObserver = NotificationCenter.default.addObserver(forName: NetworkWatcher.authorizationDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fillOnDemand() }
        }
        hostsObserver = NotificationCenter.default.addObserver(forName: TunnelsManager.hostsEnabledDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        statusObservationToken = ObservationToken({ tunnel.status }) { [weak self] status in
            if status == .active {
                self?.startUpdatingRuntimeConfiguration()
            } else if status == .inactive {
                self?.stopUpdatingRuntimeConfiguration()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let tunnel = tunnel
        updateHeader()
        toggleStatusObservationToken = ObservationToken({ tunnel.status }) { [weak self] _ in
            self?.updateHeader()
        }

        let documentView = FlippedView()
        documentView.addSubview(contentStackView)
        contentStackView.translatesAutoresizingMaskIntoConstraints = false
        let margin: CGFloat = 16
        NSLayoutConstraint.activate([
            contentStackView.topAnchor.constraint(equalTo: documentView.topAnchor, constant: margin),
            contentStackView.bottomAnchor.constraint(equalTo: documentView.bottomAnchor, constant: -margin),
            contentStackView.leadingAnchor.constraint(equalTo: documentView.leadingAnchor, constant: margin),
            contentStackView.trailingAnchor.constraint(equalTo: documentView.trailingAnchor, constant: -margin)
        ])

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = documentView
        documentView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            documentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor)
        ])

        // The tunnel's name and state, with its actions, above its details.
        let titles = NSStackView(views: [titleLabel, subtitleLabel])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 1
        let header = NSStackView()
        header.setViews([titles], in: .leading)
        header.setViews([statusSwitch, editButton, settingsButton], in: .trailing)
        // A pill as tall as Edit, not a taller circle.
        settingsButton.heightAnchor.constraint(equalTo: editButton.heightAnchor).isActive = true
        header.spacing = 10

        let containerView = NSView()
        for subview in [header, box, scrollView] {
            containerView.addSubview(subview)
            subview.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: containerView.topAnchor),
            header.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: DetailsCard.textInset),
            header.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 40),
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            containerView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            containerView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor)
        ])

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: box.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: box.trailingAnchor)
        ])

        NSLayoutConstraint.activate([
            containerView.widthAnchor.constraint(greaterThanOrEqualToConstant: 320),
            containerView.heightAnchor.constraint(greaterThanOrEqualToConstant: 120)
        ])

        view = containerView
        rebuild()
    }

    /// Builds all the groups. Only a change in the peers or a saved edit needs this, since it ends the editing of allowed IPs.
    private func rebuild() {
        updateHeader()
        updateWarnings()
        var views: [NSView] = [warningsView, sectionTitle(tr("tunnelSectionTitleInterface")), interfaceCard]
        fillInterfaceCard()
        peerCards = []
        peerValueRows = []
        dnsEditor = makeDNSEditor()
        allowedIPsEditors = [:]
        hostsEditor = TunnelsManager.areHostsEnabled ? makeHostsEditor() : nil
        let dnsViews = (dnsEditor.map { [sectionTitle(TunnelViewModel.InterfaceField.dns.localizedUIString), $0, splitDNSGroup()] } ?? [])
            + (hostsEditor.map { [sectionTitle(tr("macHostsSectionTitle")), Self.group([$0, Self.footer(tr("macHostsFooter"))])] } ?? [])
        for (index, peerData) in tunnelViewModel.peersData.enumerated() {
            let card = DetailsCard()
            peerCards.append(card)
            peerValueRows.append([:])
            fillPeerCard(at: index)
            views += [sectionTitle(tr("tunnelSectionTitlePeer")), card]
            // The DNS servers go just above the first peer's allowed IPs.
            if index == 0 {
                views += dnsViews
            }
            if let editor = makeAllowedIPsEditor(of: peerData) {
                views += [sectionTitle(TunnelViewModel.PeerField.allowedIPs.localizedUIString), editor]
            }
        }
        if tunnelViewModel.peersData.isEmpty {
            views += dnsViews
        }
        views += [sectionTitle(tr("macOnDemandSectionTitle")), onDemandStack]
        fillOnDemand()
        contentStackView.setViews(views, in: .top)
        for view in views {
            if view is DetailsCard || view is LabelledListEditor || view is WarningsView || view === onDemandStack || view.identifier == Self.groupIdentifier {
                view.widthAnchor.constraint(equalTo: contentStackView.widthAnchor).isActive = true
                contentStackView.setCustomSpacing(18, after: view)
            }
        }
    }

    // MARK: Turning on automatically

    private func fillOnDemand() {
        let rule = tunnel.onDemand ?? OnDemandRule()
        let ethernetSwitch = NSSwitch()
        ethernetSwitch.state = rule.ethernet ? .on : .off
        ethernetSwitch.target = self
        ethernetSwitch.action = #selector(ethernetSwitched(_:))
        let wiFiSwitch = NSSwitch()
        wiFiSwitch.state = rule.wiFi ? .on : .off
        wiFiSwitch.target = self
        wiFiSwitch.action = #selector(wiFiSwitched(_:))
        var rows = [Self.controlRow(tr("macOnDemandEthernet"), [ethernetSwitch]), Self.controlRow(tr("macOnDemandWiFi"), [wiFiSwitch])]
        if rule.wiFi {
            let popup = NSPopUpButton(frame: .zero, pullsDown: false)
            popup.addItems(withTitles: [tr("macOnDemandAnyNetwork"), tr("macOnDemandOnlyTheseNetworks"), tr("macOnDemandExceptTheseNetworks")])
            popup.selectItem(at: Self.wiFiNetworksChoices.firstIndex(of: rule.wiFiNetworks) ?? 0)
            popup.target = self
            popup.action = #selector(wiFiNetworksChosen(_:))
            var controls: [NSView] = [popup]
            if rule.needsNetworkNames {
                controls.insert(NSButton(title: tr("macOnDemandAddCurrentNetwork"), target: self, action: #selector(addCurrentNetwork)), at: 0)
            }
            rows.append(Self.controlRow(tr("macOnDemandWiFiNetworks"), controls))
            if rule.needsNetworkNames, let locationRow = locationRow() {
                rows.append(locationRow)
            }
        }
        let card = DetailsCard()
        card.setRows(rows)
        var views: [NSView] = [card]
        if rule.needsNetworkNames {
            let editor = LabelledListEditor(entryTitle: tr("macOnDemandNetworkName"), entryPlaceholder: tr("macOnDemandNetworkName"),
                                            isValid: { !$0.isEmpty && $0.utf8.count <= 32 })
            editor.load(rule.networks.map { ($0.name, $0.label) })
            // Not refilled, which would end the editing of the next row.
            editor.onChange = { [weak self] rows in
                self?.changeOnDemand(refilling: false) { $0.networks = rows.map { OnDemandRule.Network(name: $0.entry, label: $0.label) } }
            }
            views.append(editor)
        }
        views.append(Self.footer(tr("macOnDemandFooter")))
        onDemandStack.setViews(views, in: .top)
        for view in views {
            view.widthAnchor.constraint(equalTo: onDemandStack.widthAnchor).isActive = true
        }
    }

    private static let wiFiNetworksChoices: [OnDemandRule.WiFiNetworks] = [.any, .only, .except]

    /// Marks the groups as wide as the details.
    private static let groupIdentifier = NSUserInterfaceItemIdentifier("group")

    private static func footer(_ text: String) -> NSView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        let container = NSStackView(views: [label])
        container.edgeInsets = NSEdgeInsets(top: 0, left: DetailsCard.textInset + 2, bottom: 0, right: DetailsCard.textInset + 2)
        return container
    }

    // MARK: Split DNS

    private func splitDNSGroup() -> NSView {
        let splitDNSSwitch = NSSwitch()
        splitDNSSwitch.state = tunnel.isSplitDNSEnabled ? .on : .off
        splitDNSSwitch.target = self
        splitDNSSwitch.action = #selector(splitDNSSwitched(_:))
        let card = DetailsCard()
        card.setRows([Self.controlRow(tr("tunnelEditSplitDNS"), [splitDNSSwitch])])
        return Self.group([card, Self.footer(tr("tunnelEditSplitDNSTooltip"))])
    }

    /// Views stacked as one group of the details, like a card and its footer.
    private static func group(_ views: [NSView]) -> NSView {
        let group = NSStackView(views: views)
        group.orientation = .vertical
        group.alignment = .leading
        group.spacing = 6
        group.identifier = groupIdentifier
        for view in group.views {
            view.widthAnchor.constraint(equalTo: group.widthAnchor).isActive = true
        }
        return group
    }

    @objc private func splitDNSSwitched(_ sender: NSSwitch) {
        let isOn = sender.state == .on
        guard let configuration = tunnel.tunnelConfiguration else { return }
        if isOn && (configuration.interface.dns.isEmpty || configuration.interface.dnsSearch.isEmpty) {
            ErrorPresenter.showErrorAlert(title: tr("alertSplitDNSRequiresSearchDomainsTitle"), message: tr("alertSplitDNSRequiresSearchDomainsMessage"), from: self)
            sender.state = .off
            return
        }
        tunnelsManager.modify(tunnel: tunnel, tunnelConfiguration: configuration, isSplitDNSEnabled: isOn) { [weak self] error in
            guard let self, let error else { return }
            ErrorPresenter.showErrorAlert(error: error, from: self)
            sender.state = self.tunnel.isSplitDNSEnabled ? .on : .off
        }
    }

    /// A title, with its controls at the trailing edge, as in System Settings.
    static func controlRow(_ title: String, _ controls: [NSView]) -> NSView {
        let label = NSTextField(labelWithString: title)
        for control in controls {
            (control as? NSControl)?.controlSize = control is NSSwitch ? .mini : .small
        }
        let row = NSStackView()
        row.setViews([label], in: .leading)
        row.setViews(controls, in: .trailing)
        row.edgeInsets = NSEdgeInsets(top: 4, left: 0, bottom: 4, right: 0)
        return row
    }

    /// Explains why names can't be read yet, unless Warren may read them.
    private func locationRow() -> NSView? {
        let button: NSButton
        switch NetworkWatcher.shared.authorizationStatus {
        case .notDetermined:
            button = NSButton(title: tr("macOnDemandLocationAllow"), target: self, action: #selector(askForLocationAccess))
        case .denied, .restricted:
            button = NSButton(title: tr("macOnDemandLocationOpenSettings"), target: self, action: #selector(openLocationSettings))
        default:
            return nil
        }
        let label = NSTextField(labelWithString: tr("macOnDemandLocationNeeded"))
        label.textColor = .secondaryLabelColor
        return Self.controlRow("", [label, button])
    }

    private func changeOnDemand(refilling: Bool = true, _ change: (inout OnDemandRule) -> Void) {
        var rule = tunnel.onDemand ?? OnDemandRule()
        change(&rule)
        if let error = tunnelsManager.setOnDemand(rule, for: tunnel) {
            ErrorPresenter.showErrorAlert(error: error, from: self)
        }
        if refilling {
            fillOnDemand()
        }
    }

    @objc private func ethernetSwitched(_ sender: NSSwitch) {
        changeOnDemand { $0.ethernet = sender.state == .on }
    }

    @objc private func wiFiSwitched(_ sender: NSSwitch) {
        changeOnDemand { $0.wiFi = sender.state == .on }
    }

    @objc private func wiFiNetworksChosen(_ sender: NSPopUpButton) {
        let choice = Self.wiFiNetworksChoices[sender.indexOfSelectedItem]
        changeOnDemand { $0.wiFiNetworks = choice }
        if choice != .any && NetworkWatcher.shared.authorizationStatus == .notDetermined {
            askForLocationAccess()
        }
    }

    @objc private func addCurrentNetwork() {
        guard NetworkWatcher.shared.authorizationStatus == .authorizedAlways else {
            askForLocationAccess()
            return
        }
        guard let name = NetworkWatcher.shared.currentWiFiName else {
            ErrorPresenter.showErrorAlert(title: tr("macOnDemandNoCurrentNetwork"), message: "", from: self)
            return
        }
        changeOnDemand { rule in
            if !rule.networks.contains(where: { $0.name == name }) {
                rule.networks.append(OnDemandRule.Network(name: name, label: ""))
            }
        }
    }

    /// Says why before macOS asks, since Location access is a lot to ask for a network's name.
    @objc private func askForLocationAccess() {
        guard NetworkWatcher.shared.authorizationStatus == .notDetermined, let window = view.window else {
            openLocationSettings()
            return
        }
        let alert = NSAlert()
        alert.messageText = tr("macOnDemandLocationAlertTitle")
        alert.informativeText = tr("macOnDemandLocationAlertMessage")
        alert.addButton(withTitle: tr("macOnDemandLocationAlertContinue"))
        alert.addButton(withTitle: tr("macOnDemandLocationAlertNotNow"))
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn {
                NetworkWatcher.shared.requestAccess()
            }
        }
    }

    @objc private func openLocationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Of the saved configuration, which the allowed IPs and DNS servers show too.
    private func updateWarnings() {
        warningsView.show(tunnel.tunnelConfiguration?.warnings(others: tunnelsManager.otherTunnels(than: tunnel)) ?? [])
    }

    private func sectionTitle(_ title: String) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 0, weight: .semibold)
        // Lines up with the rows' text.
        let container = NSStackView(views: [label])
        container.edgeInsets = NSEdgeInsets(top: 0, left: DetailsCard.textInset + 2, bottom: 0, right: 0)
        return container
    }

    private func fillInterfaceCard() {
        interfaceValueRows = [:]
        statusObservationTokens = []
        let fields = Self.interfaceFields.filter { $0 == .status || !tunnelViewModel.interfaceData[$0].isEmpty }
        interfaceCard.setRows(fields.map { field in
            if field == .status {
                return statusRow()
            }
            let row = KeyValueRow()
            row.key = field.localizedUIString
            row.value = tunnelViewModel.interfaceData[field]
            interfaceValueRows[field] = row
            return row
        })
    }

    private func fillPeerCard(at index: Int) {
        let peerData = tunnelViewModel.peersData[index]
        var valueRows = [TunnelViewModel.PeerField: EditableKeyValueRow]()
        let fields = Self.peerFields.filter { !peerData[$0].isEmpty }
        peerCards[index].setRows(fields.map { field in
            let row = KeyValueRow()
            row.key = field.localizedUIString
            row.value = Self.value(of: field, in: peerData)
            valueRows[field] = row
            return row
        })
        peerValueRows[index] = valueRows
    }

    private static func value(of field: TunnelViewModel.PeerField, in peerData: TunnelViewModel.PeerData) -> String {
        switch field {
        case .persistentKeepAlive: return tr(format: "tunnelPeerPersistentKeepaliveValue (%@)", peerData[field])
        case .preSharedKey: return tr("tunnelPeerPresharedKeyEnabled")
        default: return peerData[field]
        }
    }

    private func statusRow() -> NSView {
        let row = KeyValueImageRow()
        row.key = tr("tunnelInterfaceStatus")
        let tunnel = tunnel
        row.value = Self.localizedStatusDescription(for: tunnel)
        row.valueImage = Self.image(for: tunnel)
        statusObservationTokens.append(ObservationToken({ tunnel.status }) { [weak row] _ in
            row?.value = Self.localizedStatusDescription(for: tunnel)
            row?.valueImage = Self.image(for: tunnel)
        })
        return row
    }

    // The editors edit the saved configuration, which has the labels, unlike the runtime one.

    private func makeAllowedIPsEditor(of peerData: TunnelViewModel.PeerData) -> LabelledListEditor? {
        guard let peer = tunnel.tunnelConfiguration?.peers.first(where: { $0.publicKey == peerData.publicKey }) else { return nil }
        let editor = LabelledListEditor(entryTitle: tr("macEditAllowedIPsAddress"), entryPlaceholder: "10.0.0.0/24") { IPAddressRange(from: $0) != nil }
        editor.load(Self.allowedIPRows(of: peer))
        let publicKey = peer.publicKey
        editor.onChange = { [weak self] rows in
            guard let self = self, var peer = self.tunnel.tunnelConfiguration?.peers.first(where: { $0.publicKey == publicKey }) else { return }
            peer.allowedIPs = rows.compactMap { IPAddressRange(from: $0.entry) }
            peer.allowedIPLabels = Dictionary(rows.filter { !$0.label.isEmpty }.compactMap { row in IPAddressRange(from: row.entry).map { ($0, row.label) } },
                                              uniquingKeysWith: { $1 })
            self.saveInPlace(reloadingAllowedIPs: false) { $0.replacingPeer(peer) }
        }
        allowedIPsEditors[publicKey] = editor
        return editor
    }

    private func makeDNSEditor() -> LabelledListEditor? {
        guard let interface = tunnel.tunnelConfiguration?.interface else { return nil }
        let editor = LabelledListEditor(entryTitle: tr("macEditDNSEntry"), entryPlaceholder: "1.1.1.1", isValid: Self.isValidDNSEntry)
        editor.load(Self.dnsRows(of: interface))
        editor.onChange = { [weak self] rows in
            self?.saveInPlace(reloadingAllowedIPs: true) { $0.replacingDNS(rows) }
        }
        return editor
    }


    private func makeHostsEditor() -> LabelledListEditor? {
        guard let interface = tunnel.tunnelConfiguration?.interface else { return nil }
        let editor = LabelledListEditor(entryTitle: tr("macHostsName"), entryPlaceholder: "nas.home", labelTitle: tr("macHostsAddress"),
                                        labelPlaceholder: "10.0.0.5", isLabelValid: { DNSHost.normalizedAddress($0) != nil }, isValid: DNSHost.isValidName)
        editor.load(interface.hosts.map { ($0.name, $0.address) })
        editor.onChange = { [weak self] rows in
            self?.saveInPlace(reloadingAllowedIPs: false) { $0.replacingHosts(rows) }
        }
        return editor
    }

    private static func allowedIPRows(of peer: PeerConfiguration) -> [LabelledListEditor.Row] {
        return peer.allowedIPs.map { ($0.stringRepresentation, peer.allowedIPLabels[$0] ?? "") }
    }

    private static func dnsRows(of interface: InterfaceConfiguration) -> [LabelledListEditor.Row] {
        return (interface.dns.map { $0.stringRepresentation } + interface.dnsSearch).map { ($0, interface.dnsLabels[$0] ?? "") }
    }

    /// A DNS server, or a search domain, which can't hold what separates the entries of a config line.
    private static func isValidDNSEntry(_ entry: String) -> Bool {
        return !entry.isEmpty && entry.rangeOfCharacter(from: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",#=[]"))) == nil
    }

    /// Saves an edit made in place to the saved configuration.
    /// A DNS edit can change the allowed IPs too, routing the DNS servers, which then show; an allowed IPs edit must not reload the table being edited.
    private func saveInPlace(reloadingAllowedIPs: Bool, _ change: (TunnelConfiguration) -> TunnelConfiguration) {
        guard let saved = tunnel.tunnelConfiguration else { return }
        let modified = change(saved)
        modified.name = tunnel.name
        if tunnel.isSplitDNSEnabled && (modified.interface.dns.isEmpty || modified.interface.dnsSearch.isEmpty) {
            ErrorPresenter.showErrorAlert(title: tr("alertSplitDNSRequiresSearchDomainsTitle"), message: tr("alertSplitDNSRequiresSearchDomainsMessage"), from: self)
            reloadEditors(from: saved)
            return
        }
        tunnelsManager.modify(tunnel: tunnel, tunnelConfiguration: modified) { [weak self] error in
            guard let self = self, let current = self.tunnel.tunnelConfiguration else { return }
            if let error = error {
                ErrorPresenter.showErrorAlert(error: error, from: self)
                // The tunnel kept its configuration.
                self.reloadEditors(from: current)
                return
            }
            self.updateWarnings()
            for peer in current.peers where reloadingAllowedIPs && Set(peer.allowedIPs) != Set(saved.peers.first { $0.publicKey == peer.publicKey }?.allowedIPs ?? []) {
                self.allowedIPsEditors[peer.publicKey]?.load(Self.allowedIPRows(of: peer))
            }
        }
    }

    private func reloadEditors(from configuration: TunnelConfiguration) {
        dnsEditor?.load(Self.dnsRows(of: configuration.interface))
        hostsEditor?.load(configuration.interface.hosts.map { ($0.name, $0.address) })
        for peer in configuration.peers {
            allowedIPsEditors[peer.publicKey]?.load(Self.allowedIPRows(of: peer))
        }
    }

    @objc func handleEditTunnelAction() {
        PrivateDataConfirmation.confirmAccess(to: tr("macViewPrivateData")) { [weak self] in
            guard let self = self else { return }
            guard self.tunnel.tunnelConfiguration != nil else {
                // The configuration could not be read (e.g. the keychain entry
                // is inaccessible). Opening the editor would crash, so report
                // the failure instead.
                ErrorPresenter.showErrorAlert(title: tr("macAlertCannotReadConfigTitle"), message: tr("alertTunnelActivationSavedConfigFailureMessage"), from: self)
                return
            }
            let tunnelEditVC = TunnelEditViewController(tunnelsManager: self.tunnelsManager, tunnel: self.tunnel)
            tunnelEditVC.delegate = self
            self.presentAsSheet(tunnelEditVC)
            self.tunnelEditVC = tunnelEditVC
        }
    }

    /// Its name, then its status and, while it's on, its latest handshake.
    private func updateHeader() {
        titleLabel.stringValue = tunnel.name
        var subtitle = Self.localizedStatusDescription(for: tunnel)
        if tunnel.status == .active, let handshake = tunnelViewModel.peersData.first?[.lastHandshakeTime], !handshake.isEmpty {
            subtitle += " · " + tr(format: "macDetailsLatestHandshake (%@)", handshake)
        }
        subtitleLabel.stringValue = subtitle
        statusSwitch.state = tunnel.status == .inactive || tunnel.status == .deactivating ? .off : .on
        // Turning a tunnel on or off while it's still changing only brings an error.
        statusSwitch.isEnabled = tunnel.status == .active || tunnel.status == .inactive
    }

    @objc private func statusClicked() {
        handleToggleActiveStatusAction()
        updateHeader()
    }

    @objc func handleToggleActiveStatusAction() {
        if tunnel.status == .inactive {
            tunnelsManager.startActivation(of: tunnel)
        } else if tunnel.status == .active {
            tunnelsManager.startDeactivation(of: tunnel)
        }
    }

    override func viewWillAppear() {
        if tunnel.status == .active {
            startUpdatingRuntimeConfiguration()
        }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        if let tunnelEditVC = tunnelEditVC {
            dismiss(tunnelEditVC)
        }
        stopUpdatingRuntimeConfiguration()
    }

    /// Shows the changes in the runtime configuration, ignoring any change in the peers' order.
    /// Changed values update in place, and a row appearing or going away rebuilds only its group.
    func applyTunnelConfiguration(tunnelConfiguration: TunnelConfiguration) {
        let changes = tunnelViewModel.applyConfiguration(other: tunnelConfiguration)
        guard isViewLoaded else { return }
        updateHeader()
        if !changes.peersRemovedIndices.isEmpty || !changes.peersInsertedIndices.isEmpty || peerCards.count != tunnelViewModel.peersData.count {
            rebuild()
            return
        }
        func addsOrRemovesRows<Field>(_ changes: [Field: TunnelViewModel.Changes.FieldChange]) -> Bool {
            return changes.values.contains { $0 == .added || $0 == .removed }
        }
        if addsOrRemovesRows(changes.interfaceChanges) {
            fillInterfaceCard()
        } else {
            for field in changes.interfaceChanges.keys {
                interfaceValueRows[field]?.value = tunnelViewModel.interfaceData[field]
            }
        }
        for (peerIndex, peerChanges) in changes.peerChanges {
            // The allowed IPs show the saved configuration, in their own table.
            let peerChanges = peerChanges.filter { $0.key != .allowedIPs }
            if addsOrRemovesRows(peerChanges) {
                fillPeerCard(at: peerIndex)
            } else {
                for field in peerChanges.keys {
                    peerValueRows[peerIndex][field]?.value = Self.value(of: field, in: tunnelViewModel.peersData[peerIndex])
                }
            }
        }
    }

    private func reloadRuntimeConfiguration() {
        tunnel.getRuntimeTunnelConfiguration { [weak self] tunnelConfiguration in
            guard let tunnelConfiguration = tunnelConfiguration else { return }
            self?.applyTunnelConfiguration(tunnelConfiguration: tunnelConfiguration)
        }
    }

    func startUpdatingRuntimeConfiguration() {
        reloadRuntimeConfigurationTask?.cancel()
        reloadRuntimeConfigurationTask = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                self?.reloadRuntimeConfiguration()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    func stopUpdatingRuntimeConfiguration() {
        reloadRuntimeConfiguration()
        reloadRuntimeConfigurationTask?.cancel()
        reloadRuntimeConfigurationTask = nil
    }

    private static func localizedStatusDescription(for tunnel: TunnelContainer) -> String {
        switch tunnel.status {
        case .inactive: tr("tunnelStatusInactive")
        case .activating: tr("tunnelStatusActivating")
        case .active: tr("tunnelStatusActive")
        case .deactivating: tr("tunnelStatusDeactivating")
        case .restarting: tr("tunnelStatusRestarting")
        }
    }

    private static func image(for tunnel: TunnelContainer?) -> NSImage? {
        guard let tunnel else { return nil }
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

extension TunnelDetailTableViewController: TunnelEditViewControllerDelegate {
    func tunnelSaved(tunnel: TunnelContainer) {
        tunnelViewModel = TunnelViewModel(tunnelConfiguration: tunnel.tunnelConfiguration)
        rebuild()
        self.tunnelEditVC = nil
    }

    func tunnelEditingCancelled() {
        self.tunnelEditVC = nil
    }
}

/// Lays out the groups from the top.
private class FlippedView: NSView {
    override var isFlipped: Bool {
        return true
    }
}
