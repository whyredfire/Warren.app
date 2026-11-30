// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation

/// The translations lag behind Base, and a key missing from one would show as the key itself.
private let baseStrings = Bundle.main.path(forResource: "Base", ofType: "lproj").flatMap(Bundle.init(path:))

func tr(_ key: String) -> String {
    return NSLocalizedString(key, value: baseStrings?.localizedString(forKey: key, value: key, table: nil) ?? key, comment: "")
}

func tr(format: String, _ arguments: CVarArg...) -> String {
    return String(format: tr(format), arguments: arguments)
}
