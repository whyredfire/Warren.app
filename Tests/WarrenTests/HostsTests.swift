// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
@testable import Warren
import WireGuardKit

private let privateKey = PrivateKey().base64Key
private let publicKey = PrivateKey().publicKey.base64Key

private func config(_ interfaceLines: String) -> String {
    "[Interface]\nPrivateKey = \(privateKey)\n\(interfaceLines)\n[Peer]\nPublicKey = \(publicKey)\n# Host = peer.home 10.0.0.9\nAllowedIPs = 10.0.0.0/24\n"
}

@Test func hostsRoundTrip() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("DNS = 10.0.0.53\n# Host = NAS.home 10.0.0.5\n#Host=nas.home fd00::5\n"))
    #expect(parsed.interface.hosts == [DNSHost(name: "nas.home", address: "10.0.0.5"), DNSHost(name: "nas.home", address: "fd00::5")])
    let output = parsed.asWgQuickConfig()
    #expect(output.contains("# Host = nas.home 10.0.0.5\n# Host = nas.home fd00::5\n"))
    #expect(try TunnelConfiguration(fromWgQuickConfig: output).interface.hosts == parsed.interface.hosts)
}

@Test func hostAddressesAreStoredInTheHelpersForm() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("# Host = a.home 010.0.0.5\n# Host = b.home 10.1\n# Host = c.home FD00::5\n"))
    #expect(parsed.interface.hosts.map(\.address) == ["10.0.0.5", "10.0.0.1", "fd00::5"])
    #expect(parsed.replacingHosts([("d.home", "010.0.0.9")]).interface.hosts == [DNSHost(name: "d.home", address: "10.0.0.9")])
}

@Test func otherCommentsAreNotHosts() throws {
    let parsed = try TunnelConfiguration(fromWgQuickConfig: config("# Host = nas.home\n# Host = nas home 10.0.0.5\n# Host = nas.home not-an-ip\n# a note\n"))
    // Nor is the one in the peer's section.
    #expect(parsed.interface.hosts.isEmpty)
}

@Test func hostsMakeConfigsDifferent() throws {
    let with = try TunnelConfiguration(fromWgQuickConfig: config("# Host = nas.home 10.0.0.5\n"))
    let without = try TunnelConfiguration(fromWgQuickConfig: config(""))
    #expect(with != without)
}

@Test func hostNames() {
    #expect(DNSHost.isValidName("nas.home") && DNSHost.isValidName("My-Host_1"))
    #expect(!DNSHost.isValidName("") && !DNSHost.isValidName("a..b") && !DNSHost.isValidName("../etc") && !DNSHost.isValidName("nås"))
}
