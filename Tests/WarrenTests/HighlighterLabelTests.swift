// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
import Highlighter
import WireGuardKit

/// The editor disables Save on any error span, so the labelled lines the table writes must have none.
@Test func labelledAllowedIPsHighlightWithoutErrors() {
    let config = "[Interface]\nPrivateKey = \(PrivateKey().base64Key)\nDNS = 192.168.2.5 # pihole\nDNS = home.example # lan\n\n[Peer]\nPublicKey = \(PrivateKey().publicKey.base64Key)\n"
        + "AllowedIPs = 10.0.0.0/24 # office\nAllowedIPs = 10.1.0.1/32\nAllowedIPs = fd00::/64 # lab # v6\n"
    let spans = highlight_config(config)!
    defer { free(spans) }
    var span = spans
    var types = [highlight_type]()
    while span.pointee.type != HighlightEnd {
        types.append(span.pointee.type)
        span = span.successor()
    }
    #expect(!types.contains(HighlightError))
    #expect(types.filter { $0 == HighlightComment }.count == 4)
}
