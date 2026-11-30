// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Network

public struct InterfaceConfiguration {
    public var privateKey: PrivateKey
    public var addresses = [IPAddressRange]()
    public var listenPort: UInt16?
    public var mtu: UInt16?
    public var dns = [DNSServer]()
    public var dnsSearch = [String]()
    /// What each DNS server or search domain is, kept in the config as a comment after it.
    /// Left out of `==`, so that changing only a label doesn't restart the tunnel.
    public var dnsLabels = [String: String]()
    /// Names the tunnel's own resolver answers, before its DNS servers, kept in the config as comments.
    public var hosts = [DNSHost]()

    public init(privateKey: PrivateKey) {
        self.privateKey = privateKey
    }
}

extension InterfaceConfiguration: Equatable {
    public static func == (lhs: InterfaceConfiguration, rhs: InterfaceConfiguration) -> Bool {
        let lhsAddresses = lhs.addresses.filter { $0.address is IPv4Address } + lhs.addresses.filter { $0.address is IPv6Address }
        let rhsAddresses = rhs.addresses.filter { $0.address is IPv4Address } + rhs.addresses.filter { $0.address is IPv6Address }

        return lhs.privateKey == rhs.privateKey &&
            lhsAddresses == rhsAddresses &&
            lhs.listenPort == rhs.listenPort &&
            lhs.mtu == rhs.mtu &&
            lhs.dns == rhs.dns &&
            lhs.dnsSearch == rhs.dnsSearch &&
            lhs.hosts == rhs.hosts
    }
}

/// A name and the address the tunnel's resolver answers for it.
public struct DNSHost: Equatable, Encodable, Sendable {
    public var name: String
    public var address: String

    public init(name: String, address: String) {
        self.name = name
        self.address = address
    }

    /// As the helper takes it: labels of letters, digits, hyphens and underscores.
    public static func isValidName(_ name: String) -> Bool {
        let labels = name.lowercased().split(separator: ".", omittingEmptySubsequences: false)
        return !name.isEmpty && name.count <= 253 && labels.allSatisfy { label in
            !label.isEmpty && label.count <= 63 && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }
    }

    /// The address in its standard form, which the helper reads too: Apple's parser also takes
    /// forms like `010.0.0.5` or `10.1`, which the helper's doesn't.
    public static func normalizedAddress(_ address: String) -> String? {
        IPv4Address(address).map { "\($0)" } ?? IPv6Address(address).map { "\($0)" }
    }
}
