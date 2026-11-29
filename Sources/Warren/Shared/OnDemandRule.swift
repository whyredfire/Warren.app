// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation

/// The network the Mac is on. With both up, macOS prefers Ethernet, and so do the rules.
enum NetworkIdentity: Equatable, Sendable {
    case offline
    case ethernet
    /// The name is nil while Warren may not read it, which needs Location access.
    case wiFi(name: String?)
}

extension NetworkIdentity: CustomStringConvertible {
    var description: String {
        switch self {
        case .offline: "offline"
        case .ethernet: "Ethernet"
        case .wiFi(let name): "Wi-Fi " + (name.map { "‘\($0)’" } ?? "(name unknown)")
        }
    }
}

/// When a tunnel turns on or off by itself: each time the Mac changes network, it's on where the rule
/// matches and off everywhere else.
struct OnDemandRule: Codable, Equatable, Sendable {
    enum WiFiNetworks: String, Codable, Sendable {
        case any, only, except
    }

    struct Network: Codable, Equatable, Sendable {
        var name: String
        var label: String
    }

    var ethernet = false
    var wiFi = false
    var wiFiNetworks = WiFiNetworks.any
    /// Kept while `wiFiNetworks` is `any`, so switching back doesn't lose them.
    var networks = [Network]()

    var isEnabled: Bool {
        ethernet || wiFi
    }

    var needsNetworkNames: Bool {
        wiFi && wiFiNetworks != .any
    }

    /// Whether the tunnel should be on, or nil when the network doesn't say: offline, or on a
    /// Wi-Fi network whose name the rule needs but Warren can't read.
    func wantsTunnel(on network: NetworkIdentity) -> Bool? {
        guard isEnabled else { return nil }
        switch network {
        case .offline:
            return nil
        case .ethernet:
            return ethernet
        case .wiFi(let name):
            guard wiFi else { return false }
            if wiFiNetworks == .any {
                return true
            }
            guard let name else { return nil }
            return networks.contains { $0.name == name } == (wiFiNetworks == .only)
        }
    }
}
