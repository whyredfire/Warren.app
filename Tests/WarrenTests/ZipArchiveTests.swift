// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import Testing
@testable import Warren

@Test func zipRoundTrip() throws {
    let zip = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".zip")
    defer { try? FileManager.default.removeItem(at: zip) }
    try ZipArchive.archive(inputs: [("home.conf", Data("a".utf8)), ("work/vpn.conf", Data("b".utf8)), ("notes.txt", Data("c".utf8))], to: zip)
    let files = try ZipArchive.unarchive(url: zip, requiredFileExtensions: ["CONF"]).sorted { $0.fileBaseName < $1.fileBaseName }
    #expect(files.map(\.fileBaseName) == ["home", "work:vpn"])
    #expect(files.map { String(decoding: $0.contents, as: UTF8.self) } == ["a", "b"])
}

@Test func unzippingSomethingElseFails() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".zip")
    defer { try? FileManager.default.removeItem(at: file) }
    try Data("not a zip".utf8).write(to: file)
    #expect(throws: ZipArchiveError.badArchive) { try ZipArchive.unarchive(url: file, requiredFileExtensions: ["conf"]) }
}
