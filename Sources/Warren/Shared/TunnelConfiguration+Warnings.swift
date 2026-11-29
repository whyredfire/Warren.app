// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Network

/// A likely mistake in a configuration that's still valid.
enum ConfigurationWarning: Equatable {
    /// The peer's number, counting from 1.
    case peerWithoutEndpoint(peer: Int)
    case allowedIPInSeveralPeers(String)
    case fullTunnelWithoutIPv6
    case fullTunnelWithoutDNS
    case dnsServerOutsideTunnel(String)
    /// `isAbove`: the other tunnel is higher in the list, so it takes the traffic.
    case overlapsTunnel(allowedIP: String, tunnel: String, otherAllowedIP: String, isAbove: Bool)

    var message: String {
        switch self {
        case .peerWithoutEndpoint(let peer):
            return tr(format: "warningPeerWithoutEndpoint (%d)", peer)
        case .allowedIPInSeveralPeers(let allowedIP):
            return tr(format: "warningAllowedIPInSeveralPeers (%@)", allowedIP)
        case .fullTunnelWithoutIPv6:
            return tr("warningFullTunnelWithoutIPv6")
        case .fullTunnelWithoutDNS:
            return tr("warningFullTunnelWithoutDNS")
        case .dnsServerOutsideTunnel(let server):
            return tr(format: "warningDNSServerOutsideTunnel (%@)", server)
        case .overlapsTunnel(let allowedIP, let tunnel, let otherAllowedIP, let isAbove):
            return isAbove
                ? tr(format: "warningOverlapsTunnelAbove (%@ %@ %@)", allowedIP, tunnel, otherAllowedIP)
                : tr(format: "warningOverlapsTunnelBelow (%@ %@ %@)", allowedIP, tunnel, otherAllowedIP)
        }
    }
}

extension TunnelConfiguration {
    /// `others` are the other tunnels, each with whether it's higher in the list, which decides who
    /// gets the traffic their allowed IPs share.
    func warnings(others: [(name: String, configuration: TunnelConfiguration, isAbove: Bool)] = []) -> [ConfigurationWarning] {
        var warnings = [ConfigurationWarning]()
        // Without a listen port this Mac can only reach a peer, not wait for it.
        if interface.listenPort == nil {
            for (index, peer) in peers.enumerated() where peer.endpoint == nil {
                warnings.append(.peerWithoutEndpoint(peer: index + 1))
            }
        }

        // WireGuard sends a range's traffic to one peer only; a more specific range in another peer is fine.
        var seen = Set<IPAddressRange>()
        var repeated = [IPAddressRange]()
        for range in peers.flatMap({ Set($0.allowedIPs.map(\.masked)) }) where !seen.insert(range).inserted && !repeated.contains(range) {
            repeated.append(range)
        }
        warnings += repeated.map { .allowedIPInSeveralPeers($0.stringRepresentation) }

        let allowedIPs = peers.flatMap(\.allowedIPs)
        let routesAllIPv4 = allowedIPs.contains { $0.address is IPv4Address && $0.networkPrefixLength == 0 }
        let routesAllIPv6 = allowedIPs.contains { $0.address is IPv6Address && $0.networkPrefixLength == 0 }
        if routesAllIPv4 && !routesAllIPv6 {
            warnings.append(.fullTunnelWithoutIPv6)
        }
        if (routesAllIPv4 || routesAllIPv6) && interface.dns.isEmpty {
            warnings.append(.fullTunnelWithoutDNS)
        }
        // A public resolver outside the tunnel still answers, over the usual connection, often on purpose.
        for server in interface.dns {
            guard let address = IPAddressRange(from: server.stringRepresentation), address.isPrivate else { continue }
            if !allowedIPs.contains(where: { $0.contains(address) }) {
                warnings.append(.dnsServerOutsideTunnel(server.stringRepresentation))
            }
        }

        // Routing everything overlaps every tunnel, on purpose, so only narrower ranges count.
        let ownRanges = allowedIPs.filter { $0.networkPrefixLength > 0 }
        for other in others {
            let otherRanges = other.configuration.peers.flatMap(\.allowedIPs).filter { $0.networkPrefixLength > 0 }
            for range in ownRanges {
                guard let otherRange = otherRanges.first(where: { $0.overlaps(range) }) else { continue }
                warnings.append(.overlapsTunnel(allowedIP: range.stringRepresentation, tunnel: other.name,
                                                otherAllowedIP: otherRange.stringRepresentation, isAbove: other.isAbove))
            }
        }
        return warnings
    }
}

extension IPAddressRange {
    /// Whether every address of `other` is in this range.
    func contains(_ other: IPAddressRange) -> Bool {
        guard (address is IPv4Address) == (other.address is IPv4Address), networkPrefixLength <= other.networkPrefixLength else {
            return false
        }
        let mask = subnetMask().rawValue
        return zip(zip(address.rawValue, other.address.rawValue), mask).allSatisfy { addresses, mask in
            addresses.0 & mask == addresses.1 & mask
        }
    }

    /// The private and carrier-grade NAT ranges, and IPv6's unique local addresses.
    var isPrivate: Bool {
        ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10", "fc00::/7"]
            .compactMap { IPAddressRange(from: $0) }
            .contains { $0.contains(self) }
    }

    func overlaps(_ other: IPAddressRange) -> Bool {
        contains(other) || other.contains(self)
    }

    /// The range with its host bits cleared, so that 10.0.0.1/24 and 10.0.0.0/24 compare equal.
    var masked: IPAddressRange {
        IPAddressRange(from: "\(maskedAddress())/\(networkPrefixLength)") ?? self
    }
}

extension TunnelsManager {
    /// The tunnels other than `tunnel`, each with whether it's higher in the list. A new tunnel goes to the bottom.
    func otherTunnels(than tunnel: TunnelContainer?) -> [(name: String, configuration: TunnelConfiguration, isAbove: Bool)] {
        let ownIndex = tunnel.flatMap { index(of: $0) } ?? Int.max
        return (0..<numberOfTunnels()).compactMap { index in
            let other = self.tunnel(at: index)
            guard other !== tunnel, let configuration = other.tunnelConfiguration else { return nil }
            return (other.name, configuration, index < ownIndex)
        }
    }
}
