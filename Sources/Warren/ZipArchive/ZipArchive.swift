// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation

enum ZipArchiveError: WireGuardAppError {
    case cantOpenInputZipFile
    case cantOpenOutputZipFileForWriting
    case badArchive
    case noTunnelsInZipArchive

    var alertText: AlertText {
        switch self {
        case .cantOpenInputZipFile:
            return (tr("alertCantOpenInputZipFileTitle"), tr("alertCantOpenInputZipFileMessage"))
        case .cantOpenOutputZipFileForWriting:
            return (tr("alertCantOpenOutputZipFileForWritingTitle"), tr("alertCantOpenOutputZipFileForWritingMessage"))
        case .badArchive:
            return (tr("alertBadArchiveTitle"), tr("alertBadArchiveMessage"))
        case .noTunnelsInZipArchive:
            return (tr("alertNoTunnelsInImportedZipArchiveTitle"), tr("alertNoTunnelsInImportedZipArchiveMessage"))
        }
    }
}

/// Zips and unzips with ditto, as Finder does.
enum ZipArchive {
    static func archive(inputs: [(fileName: String, contents: Data)], to destinationURL: URL) throws(ZipArchiveError) {
        do {
            try withTemporaryDirectory { directory in
                for input in inputs {
                    // A slash would make a folder; Finder shows a colon as a slash.
                    try input.contents.write(to: directory.appending(path: input.fileName.replacingOccurrences(of: "/", with: ":")))
                }
                // Without the files' extended attributes, which other apps would see as extra "._" files.
                try ditto("-c", "-k", "--norsrc", "--noextattr", "--noacl",
                          directory.path(percentEncoded: false), destinationURL.path(percentEncoded: false))
            }
        } catch {
            throw .cantOpenOutputZipFileForWriting
        }
    }

    /// ditto keeps every file inside the folder it unzips into, even one named ../x or /x.
    static func unarchive(url: URL, requiredFileExtensions: [String]) throws(ZipArchiveError) -> [(fileBaseName: String, contents: Data)] {
        let extensions = Set(requiredFileExtensions.map { $0.lowercased() })
        do {
            return try withTemporaryDirectory { directory in
                guard (try? ditto("-x", "-k", url.path(percentEncoded: false), directory.path(percentEncoded: false))) != nil else {
                    throw ZipArchiveError.badArchive
                }
                let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey])?
                    .compactMap { $0 as? URL } ?? []
                return try files
                    .filter { extensions.contains($0.pathExtension.lowercased()) && (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
                    .map { (fileBaseName: $0.deletingPathExtension().lastPathComponent, contents: try Data(contentsOf: $0)) }
            }
        } catch let error as ZipArchiveError {
            throw error
        } catch {
            throw .cantOpenInputZipFile
        }
    }

    private static func ditto(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func withTemporaryDirectory<T>(_ body: (URL) throws -> T) throws -> T {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        return try body(directory)
    }
}
