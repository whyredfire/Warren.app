// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import CoreLocation
import CoreWLAN
import Network

/// Tells which network the Mac is on, and when that changes. macOS only gives apps the Wi-Fi
/// network's name with Location access, which Warren asks for when a rule first needs names.
@MainActor
final class NetworkWatcher: NSObject {
    static let shared = NetworkWatcher()
    static let authorizationDidChangeNotification = Notification.Name("NetworkWatcherAuthorizationDidChange")

    var onChange: ((NetworkIdentity) -> Void)?

    // Watched one interface type at a time, so a tunnel becoming the default route doesn't hide them.
    private let ethernetMonitor = NWPathMonitor(requiredInterfaceType: .wiredEthernet)
    private let wiFiMonitor = NWPathMonitor(requiredInterfaceType: .wifi)
    private var isEthernetUp = false
    private var isWiFiUp = false
    private var lastNetwork: NetworkIdentity?
    private var pendingCheck: Task<Void, Never>?
    private lazy var locationManager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        return manager
    }()

    func start() {
        ethernetMonitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated {
                self?.isEthernetUp = path.status == .satisfied
                self?.scheduleCheck()
            }
        }
        wiFiMonitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated {
                self?.isWiFiUp = path.status == .satisfied
                self?.scheduleCheck()
            }
        }
        ethernetMonitor.start(queue: .main)
        wiFiMonitor.start(queue: .main)
        // Moving to another Wi-Fi network can leave the path as it was.
        CWWiFiClient.shared().delegate = self
        try? CWWiFiClient.shared().startMonitoringEvent(with: .ssidDidChange)
    }

    var currentWiFiName: String? {
        CWWiFiClient.shared().interface()?.ssid()
    }

    var authorizationStatus: CLAuthorizationStatus {
        locationManager.authorizationStatus
    }

    func requestAccess() {
        locationManager.requestWhenInUseAuthorization()
    }

    /// Waits for the network to settle, as joining one, or a tunnel coming up, brings several updates.
    private func scheduleCheck() {
        pendingCheck?.cancel()
        pendingCheck = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            let network: NetworkIdentity = isEthernetUp ? .ethernet : isWiFiUp ? .wiFi(name: currentWiFiName) : .offline
            guard network != lastNetwork else { return }
            lastNetwork = network
            onChange?(network)
        }
    }
}

extension NetworkWatcher: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            // With access, the name of the Wi-Fi network becomes known.
            self.scheduleCheck()
            NotificationCenter.default.post(name: Self.authorizationDidChangeNotification, object: nil)
        }
    }
}

extension NetworkWatcher: CWEventDelegate {
    nonisolated func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in self.scheduleCheck() }
    }
}
