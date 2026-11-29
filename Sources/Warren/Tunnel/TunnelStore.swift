// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Security

/// Keeps the tunnels' configurations in a single item of the login keychain,
/// so that the keychain asks at most once for access to all of them.
enum TunnelStore {
    struct Tunnel: Codable {
        var config: String
        var isSplitDNSEnabled: Bool
        var position: Int?
        var onDemand: OnDemandRule?
    }

    /// The service the tunnels were kept under before the app was renamed to Warren.
    private static let legacyService = "dev.whyredfire.wireguard"

    private static var query: [CFString: Any] {
        query(service: Bundle.main.bundleIdentifier!)
    }

    private static func query(service: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "tunnels"]
    }

    static func load() throws -> [String: Tunnel] {
        if let data = try data(service: Bundle.main.bundleIdentifier!) {
            return try JSONDecoder().decode([String: Tunnel].self, from: data)
        }
        guard let data = try data(service: legacyService) else { return [:] }
        // Copies them to the new item, leaving the old one in place.
        let tunnels = try JSONDecoder().decode([String: Tunnel].self, from: data)
        try save(tunnels)
        return tunnels
    }

    private static func data(service: String) throws -> Data? {
        var query = query(service: service)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else { throw error(status) }
        return data
    }

    static func save(_ tunnels: [String: Tunnel]) throws {
        let data = try JSONEncoder().encode(tunnels)
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData] = data
            item[kSecAttrLabel] = "Warren Tunnels"
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw error(status) }
    }

    private static func error(_ status: OSStatus) -> Error {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
        return NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: message])
    }
}
