// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
@testable import Warren
import WireGuardKit

private func configuration(_ body: String, name: String = "test") throws -> TunnelConfiguration {
    try TunnelConfiguration(fromWgQuickConfig: "[Interface]\nPrivateKey = \(PrivateKey().base64Key)\n" + body, called: name)
}

private func peer(_ allowedIPs: String, endpoint: Bool = true) -> String {
    "[Peer]\nPublicKey = \(PrivateKey().publicKey.base64Key)\nAllowedIPs = \(allowedIPs)\n" + (endpoint ? "Endpoint = 192.0.2.1:51820\n" : "")
}

@Test func cleanFullTunnelHasNoWarnings() throws {
    let config = try configuration("DNS = 10.0.0.1\n" + peer("0.0.0.0/0, ::/0"))
    #expect(config.warnings().isEmpty)
}

@Test func fullTunnelWithoutIPv6OrDNS() throws {
    let config = try configuration(peer("0.0.0.0/0"))
    #expect(config.warnings() == [.fullTunnelWithoutIPv6, .fullTunnelWithoutDNS])
}

@Test func privateDNSServerOutsideTheAllowedIPs() throws {
    // Only private servers: a public one answers over the usual connection.
    let config = try configuration("DNS = 10.9.0.1, 10.0.0.53, 1.1.1.1, 2606:4700:4700::1111, fd00::53\n" + peer("10.0.0.0/24"))
    #expect(config.warnings() == [.dnsServerOutsideTunnel("10.9.0.1"), .dnsServerOutsideTunnel("fd00::53")])
}

@Test func peerWithoutEndpointUnlessListening() throws {
    #expect(try configuration(peer("10.0.0.0/24", endpoint: false)).warnings() == [.peerWithoutEndpoint(peer: 1)])
    #expect(try configuration("ListenPort = 51820\n" + peer("10.0.0.0/24", endpoint: false)).warnings().isEmpty)
}

@Test func sameAllowedIPInTwoPeers() throws {
    // A more specific range in another peer is fine; the same one, however written, isn't.
    let config = try configuration(peer("10.0.0.0/24") + peer("10.0.0.7/24, 10.0.0.128/25"))
    #expect(config.warnings() == [.allowedIPInSeveralPeers("10.0.0.0/24")])
}

@Test func overlapsOtherTunnels() throws {
    let config = try configuration(peer("10.0.0.0/16, 0.0.0.0/0, ::/0"))
    let office = try configuration(peer("10.0.5.0/24"), name: "office")
    let home = try configuration(peer("192.168.1.0/24"), name: "home")
    let everything = try configuration(peer("0.0.0.0/0"), name: "everything")
    let warnings = config.warnings(others: [("office", office, true), ("home", home, false), ("everything", everything, false)])
    #expect(warnings.contains(.overlapsTunnel(allowedIP: "10.0.0.0/16", tunnel: "office", otherAllowedIP: "10.0.5.0/24", isAbove: true)))
    #expect(!warnings.contains { if case .overlapsTunnel(_, let tunnel, _, _) = $0 { tunnel != "office" } else { false } })
}

@Test func rangeContainment() throws {
    let wide = try #require(IPAddressRange(from: "10.0.0.0/8"))
    let narrow = try #require(IPAddressRange(from: "10.20.0.0/16"))
    let v6 = try #require(IPAddressRange(from: "::/0"))
    let other = try #require(IPAddressRange(from: "11.0.0.0/8"))
    #expect(wide.contains(narrow) && !narrow.contains(wide) && narrow.overlaps(wide))
    #expect(!v6.contains(narrow) && !wide.overlaps(other))
}
