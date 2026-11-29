// swift-tools-version:6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

// Copied into the app bundle by scripts/build.sh.
let appLocalizations = [
    "Base", "ca", "de", "es", "fa", "fi", "fr", "id", "it", "ja",
    "ko", "pa", "pl", "ro", "ru", "sl", "tr", "zh-Hans", "zh-Hant"
]

let package = Package(
    name: "Warren",
    platforms: [
        .macOS(.v26)
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1")
    ],
    targets: [
        .target(
            name: "WireGuardKit",
            dependencies: ["WireGuardKitC"]
        ),
        .target(
            name: "WireGuardKitC",
            publicHeadersPath: "."
        ),
        .target(
            name: "RingLogger",
            exclude: ["test_ringlogger.c"],
            publicHeadersPath: "."
        ),
        .target(
            name: "Highlighter",
            publicHeadersPath: "."
        ),
        .target(
            name: "Minizip",
            exclude: ["MiniZip64_info.txt"],
            publicHeadersPath: ".",
            linkerSettings: [.linkedLibrary("z")]
        ),
        .executableTarget(
            name: "Warren",
            dependencies: ["WireGuardKit", "RingLogger", "Highlighter", "Minizip", .product(name: "Sparkle", package: "Sparkle")],
            exclude: appLocalizations.map { "\($0).lproj" } + [
                "UI/macOS/Resources",
                "UI/macOS/Info.plist",
                "UI/macOS/Warren.entitlements"
            ],
            // scripts/build.sh puts Sparkle in the app's Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(
            name: "WarrenTests",
            dependencies: ["Warren"]
        )
    ]
)
