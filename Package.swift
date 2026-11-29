// swift-tools-version: 6.0
// NexIsland — a native macOS productivity companion anchored to the MacBook notch.

import PackageDescription

let package = Package(
    name: "NexIsland",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NexIsland", targets: ["NexIsland"]),
        .library(name: "NexIslandCore", targets: ["NexIslandCore"]),
        .library(name: "NexIslandNotch", targets: ["NexIslandNotch"]),
        .library(name: "NexIslandShell", targets: ["NexIslandShell"]),
        .library(name: "NexIslandWindow", targets: ["NexIslandWindow"])
    ],
    targets: [
        // Pure domain + design system. No AppKit window code, no feature code.
        .target(name: "NexIslandCore"),

        // Screen / notch discovery. Maps AppKit's NSScreen onto Core value types.
        .target(
            name: "NexIslandNotch",
            dependencies: ["NexIslandCore"]
        ),

        // SwiftUI presentation layer. Knows nothing about NSPanel.
        .target(
            name: "NexIslandShell",
            dependencies: ["NexIslandCore"]
        ),

        // The floating AppKit panel. Hosts *any* SwiftUI content, so it does not
        // depend on NexIslandShell — the app layer wires the two together.
        .target(
            name: "NexIslandWindow",
            dependencies: ["NexIslandCore", "NexIslandNotch"]
        ),

        // Application entry point + composition root.
        .executableTarget(
            name: "NexIsland",
            dependencies: [
                "NexIslandCore",
                "NexIslandNotch",
                "NexIslandShell",
                "NexIslandWindow"
            ]
        ),

        .testTarget(
            name: "NexIslandCoreTests",
            dependencies: ["NexIslandCore"]
        ),
        .testTarget(
            name: "NexIslandNotchTests",
            dependencies: ["NexIslandNotch", "NexIslandCore"]
        )
    ]
)
