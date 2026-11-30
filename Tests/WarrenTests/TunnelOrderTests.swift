// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
@testable import Warren

private func moved(_ list: [String], _ moves: [(from: Int, to: Int)]) -> [String] {
    var list = list
    for move in moves {
        list.insert(list.remove(at: move.from), at: move.to)
    }
    return list
}

private let list = ["a", "b", "c", "d", "e"]

@Test(arguments: [
    ([1, 4], -1, ["b", "a", "c", "e", "d"]),
    ([0, 3], -1, ["a", "b", "d", "c", "e"]), // the top one stays
    ([0, 1], -1, list),
    ([3, 4], 1, list),
    ([1, 3], 1, ["a", "c", "b", "e", "d"])
])
func arrows(rows: [Int], offset: Int, result: [String]) {
    #expect(moved(list, TunnelsManager.moves(of: IndexSet(rows), by: offset, count: list.count)) == result)
}

@Test func listOrder() {
    let stored: [(name: String, position: Int?)] = [("old", nil), ("b", 1), ("Zed", nil), ("a", 0), ("c", 1)]
    #expect(stored.sorted(by: TunnelsManager.isInListOrder).map(\.name) == ["a", "b", "c", "old", "Zed"])
}

@Test func savingKeepsUnreadableTunnelsUnlessTheirNameIsTaken() {
    let tunnel = { (config: String, position: Int?) in TunnelStore.Tunnel(config: config, isSplitDNSEnabled: false, position: position) }
    let stored = TunnelsManager.storedTunnels([("b", tunnel("new b", nil)), ("a", tunnel("a", nil))],
                                              unreadable: ["b": tunnel("old b", 0), "y": tunnel("y", 5), "x": tunnel("x", 1)])
    #expect(stored.mapValues(\.config) == ["b": "new b", "a": "a", "x": "x", "y": "y"])
    #expect(stored.mapValues(\.position) == ["b": 0, "a": 1, "x": 2, "y": 3])
}
