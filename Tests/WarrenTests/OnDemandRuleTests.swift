// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
@testable import Warren

private let home = OnDemandRule.Network(name: "Home", label: "")

@Test func disabledRuleHasNoOpinion() {
    #expect(OnDemandRule().wantsTunnel(on: .ethernet) == nil)
    #expect(OnDemandRule(networks: [home]).wantsTunnel(on: .wiFi(name: "Home")) == nil)
}

@Test func offlineHasNoOpinion() {
    #expect(OnDemandRule(ethernet: true, wiFi: true).wantsTunnel(on: .offline) == nil)
}

@Test func interfaceTypes() {
    let wiFiOnly = OnDemandRule(wiFi: true)
    #expect(wiFiOnly.wantsTunnel(on: .wiFi(name: nil)) == true)
    #expect(wiFiOnly.wantsTunnel(on: .ethernet) == false)
    let ethernetOnly = OnDemandRule(ethernet: true)
    #expect(ethernetOnly.wantsTunnel(on: .ethernet) == true)
    #expect(ethernetOnly.wantsTunnel(on: .wiFi(name: "Home")) == false)
}

@Test func networkLists() {
    let only = OnDemandRule(wiFi: true, wiFiNetworks: .only, networks: [home])
    #expect(only.wantsTunnel(on: .wiFi(name: "Home")) == true)
    #expect(only.wantsTunnel(on: .wiFi(name: "Cafe")) == false)
    let except = OnDemandRule(wiFi: true, wiFiNetworks: .except, networks: [home])
    #expect(except.wantsTunnel(on: .wiFi(name: "Home")) == false)
    #expect(except.wantsTunnel(on: .wiFi(name: "Cafe")) == true)
}

@Test func unknownNameHasNoOpinionWhenTheListMatters() {
    #expect(OnDemandRule(wiFi: true, wiFiNetworks: .only, networks: [home]).wantsTunnel(on: .wiFi(name: nil)) == nil)
    #expect(OnDemandRule(wiFi: true, wiFiNetworks: .except, networks: [home]).wantsTunnel(on: .wiFi(name: nil)) == nil)
}

@Test func storedTunnelsWithoutARuleStillDecode() throws {
    let json = Data(#"{"config": "", "isSplitDNSEnabled": false}"#.utf8)
    #expect(try JSONDecoder().decode(TunnelStore.Tunnel.self, from: json).onDemand == nil)
}
