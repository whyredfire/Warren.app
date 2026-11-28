// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
@testable import WireGuard
import WireGuardKit

private let privateKey = PrivateKey().base64Key
private let publicKey = PrivateKey().publicKey.base64Key

private func config(_ allowedIPLines: String) -> String {
    "[Interface]\nPrivateKey = \(privateKey)\n\n[Peer]\nPublicKey = \(publicKey)\n\(allowedIPLines)"
}

@Test func labelsRoundTrip() throws {
    let text = config("AllowedIPs = 10.0.0.0/24 # office\nAllowedIPs = 10.1.0.1/32\nAllowedIPs = fd00::/64 # lab # v6\n")
    let parsed = try TunnelConfiguration(fromWgQuickConfig: text)
    let peer = try #require(parsed.peers.first)
    #expect(peer.allowedIPs.map(\.stringRepresentation) == ["10.0.0.0/24", "10.1.0.1/32", "fd00::/64"])
    #expect(peer.allowedIPLabels == [IPAddressRange(from: "10.0.0.0/24")!: "office", IPAddressRange(from: "fd00::/64")!: "lab # v6"])
    let output = parsed.asWgQuickConfig()
    #expect(output.contains("AllowedIPs = 10.0.0.0/24 # office\nAllowedIPs = 10.1.0.1/32\nAllowedIPs = fd00::/64 # lab # v6\n"))
    #expect(try TunnelConfiguration(fromWgQuickConfig: output).peers.first?.allowedIPLabels == peer.allowedIPLabels)
}

@Test func unlabeledOutputIsUnchanged() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("AllowedIPs = 10.0.0.0/24, 10.1.0.1/32\n"))
    #expect(parsed.asWgQuickConfig().contains("AllowedIPs = 10.0.0.0/24, 10.1.0.1/32\n"))
}

@Test func commentOnLineWithSeveralIPsIsDropped() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("AllowedIPs = 10.0.0.0/24, 10.1.0.1/32 # both\n"))
    #expect(parsed.peers.first?.allowedIPLabels.isEmpty == true)
}

@Test func labelsDontMakeConfigsDifferent() throws {
    let labeled = try TunnelConfiguration(fromWgQuickConfig: config("AllowedIPs = 10.0.0.0/24 # office\n"))
    let unlabeled = try TunnelConfiguration(fromWgQuickConfig: config("AllowedIPs = 10.0.0.0/24\n"))
    #expect(labeled == unlabeled)
}

@Test func replacingAPeerKeepsTheOthers() throws {
    let otherKey = PrivateKey().publicKey.base64Key
    let text = config("AllowedIPs = 10.0.0.0/24 # office\n") + "\n[Peer]\nPublicKey = \(otherKey)\nAllowedIPs = 10.9.0.0/16 # other\n"
    let parsed = try TunnelConfiguration(fromWgQuickConfig: text, called: "t")
    var peer = parsed.peers[0]
    peer.allowedIPs.append(IPAddressRange(from: "10.2.0.0/16")!)
    peer.allowedIPLabels[peer.allowedIPs[1]] = "new"
    let replaced = parsed.replacingPeer(peer)
    #expect(replaced.name == "t")
    #expect(replaced.peers[0].allowedIPs.map(\.stringRepresentation) == ["10.0.0.0/24", "10.2.0.0/16"])
    #expect(replaced.peers[0].allowedIPLabels.count == 2)
    #expect(replaced.peers[1].allowedIPLabels == [IPAddressRange(from: "10.9.0.0/16")!: "other"])
    // Changing only a label keeps the configuration equal, so the tunnel doesn't restart.
    var relabelled = parsed.peers[0]
    relabelled.allowedIPLabels[relabelled.allowedIPs[0]] = "home"
    #expect(parsed.replacingPeer(relabelled) == parsed)
}

@Test func dnsLabelsRoundTrip() throws {
    let text = "[Interface]\nPrivateKey = \(privateKey)\nDNS = 192.168.2.5 # pihole\nDNS = 1.1.1.1\nDNS = home.example # lan\n\n[Peer]\nPublicKey = \(publicKey)\nAllowedIPs = 10.0.0.0/24\n"
    let parsed = try TunnelConfiguration(fromWgQuickConfig: text)
    #expect(parsed.interface.dns.map(\.stringRepresentation) == ["192.168.2.5", "1.1.1.1"])
    #expect(parsed.interface.dnsSearch == ["home.example"])
    #expect(parsed.interface.dnsLabels == ["192.168.2.5": "pihole", "home.example": "lan"])
    let output = parsed.asWgQuickConfig()
    #expect(output.contains("DNS = 192.168.2.5 # pihole\nDNS = 1.1.1.1\nDNS = home.example # lan\n"))
    #expect(try TunnelConfiguration(fromWgQuickConfig: output).interface.dnsLabels == parsed.interface.dnsLabels)
    let unlabeled = try TunnelConfiguration(fromWgQuickConfig: "[Interface]\nPrivateKey = \(privateKey)\nDNS = 1.1.1.1, home.example\n")
    #expect(unlabeled.asWgQuickConfig().contains("DNS = 1.1.1.1, home.example\n"))
    #expect(unlabeled == (try TunnelConfiguration(fromWgQuickConfig: "[Interface]\nPrivateKey = \(privateKey)\nDNS = 1.1.1.1 # cf\nDNS = home.example\n")))
}

@Test func replacingDNSSplitsServersFromDomains() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("AllowedIPs = 10.0.0.0/24 # office\n"), called: "t")
    let replaced = parsed.replacingDNS([("192.168.2.5", "pihole"), ("home.example", ""), ("1.1.1.1", "")])
    #expect(replaced.interface.dns.map(\.stringRepresentation) == ["192.168.2.5", "1.1.1.1"])
    #expect(replaced.interface.dnsSearch == ["home.example"])
    #expect(replaced.interface.dnsLabels == ["192.168.2.5": "pihole"])
    // Without private IPs excluded, the peer's allowed IPs stay as they are.
    #expect(replaced.peers[0].allowedIPs == parsed.peers[0].allowedIPs)
    #expect(replaced.peers[0].allowedIPLabels == parsed.peers[0].allowedIPLabels)
}

@Test func replacingDNSKeepsRoutingItWithPrivateIPsExcluded() throws {
    let excluded = TunnelViewModel.PeerData.ipv4DefaultRouteModRFC1918String.joined(separator: ", ")
    let text = "[Interface]\nPrivateKey = \(privateKey)\nDNS = 192.168.2.5\n\n[Peer]\nPublicKey = \(publicKey)\nAllowedIPs = \(excluded), 192.168.2.5/32\n"
    let parsed = try TunnelConfiguration(fromWgQuickConfig: text)
    let allowedIPs = Set(parsed.replacingDNS([("10.9.9.9", "")]).peers[0].allowedIPs.map(\.stringRepresentation))
    #expect(allowedIPs.contains("10.9.9.9/32"))
    #expect(!allowedIPs.contains("192.168.2.5/32"))
    #expect(allowedIPs.isSuperset(of: TunnelViewModel.PeerData.ipv4DefaultRouteModRFC1918String))
}

@Test func labelWithNewlineStaysOnItsLine() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("AllowedIPs = 10.0.0.0/24\n"))
    var peer = parsed.peers[0]
    peer.allowedIPLabels[peer.allowedIPs[0]] = "a\nb"
    let output = TunnelConfiguration(name: nil, interface: parsed.interface, peers: [peer]).asWgQuickConfig()
    #expect(output.contains("AllowedIPs = 10.0.0.0/24 # a b\n"))
}
