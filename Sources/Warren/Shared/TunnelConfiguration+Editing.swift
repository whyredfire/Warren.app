// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation

extension TunnelConfiguration {
    /// The configuration with the peer that has the same public key replaced by `peer`.
    func replacingPeer(_ peer: PeerConfiguration) -> TunnelConfiguration {
        let peers = self.peers.map { $0.publicKey == peer.publicKey ? peer : $0 }
        return TunnelConfiguration(name: name, interface: interface, peers: peers)
    }

    /// The configuration with these DNS servers and search domains, in this order, each with its label.
    /// With private IPs excluded, the only peer keeps routing the DNS servers, as the tunnel editor does.
    func replacingDNS(_ entries: [(entry: String, label: String)]) -> TunnelConfiguration {
        var interface = self.interface
        interface.dns = []
        interface.dnsSearch = []
        interface.dnsLabels = [:]
        for (entry, label) in entries {
            let key: String
            if let server = DNSServer(from: entry) {
                interface.dns.append(server)
                key = server.stringRepresentation
            } else {
                interface.dnsSearch.append(entry)
                key = entry
            }
            if !label.isEmpty {
                interface.dnsLabels[key] = label
            }
        }

        var peers = self.peers
        let allowedIPs = peers.first?.allowedIPs.map { $0.stringRepresentation } ?? []
        if TunnelViewModel.PeerData.excludePrivateIPsFieldStates(isSinglePeer: peers.count == 1, allowedIPs: Set(allowedIPs)).excludePrivateIPsValue {
            let routes = { (servers: [DNSServer]) in TunnelViewModel.PeerData.normalizedIPAddressRangeStrings(servers.map { $0.stringRepresentation }) }
            let oldRoutes = routes(self.interface.dns)
            peers[0].allowedIPs = (allowedIPs.filter { !oldRoutes.contains($0) } + routes(interface.dns)).compactMap { IPAddressRange(from: $0) }
        }
        return TunnelConfiguration(name: name, interface: interface, peers: peers)
    }

    /// The configuration with these hosts, each a name and its address.
    func replacingHosts(_ rows: [(entry: String, label: String)]) -> TunnelConfiguration {
        var interface = self.interface
        interface.hosts = rows.compactMap { row in DNSHost.normalizedAddress(row.label).map { DNSHost(name: row.entry.lowercased(), address: $0) } }
        return TunnelConfiguration(name: name, interface: interface, peers: peers)
    }
}
