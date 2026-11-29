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
        // MARK: Domain
        //
        // Pure domain model, design system, and the *ports* every other layer
        // talks through (storage, notifications, calendar access). No AppKit
        // window code, no SwiftData, no EventKit, no feature code.
        .target(name: "NexIslandCore"),

        // MARK: Infrastructure (implements NexIslandCore's ports)

        /// SwiftData + UserDefaults adapters.
        .target(
            name: "NexIslandPersistence",
            dependencies: ["NexIslandCore"]
        ),

        /// UserNotifications adapter.
        .target(
            name: "NexIslandNotifications",
            dependencies: ["NexIslandCore"]
        ),

        /// Apple Music and Spotify adapters: distributed notifications for
        /// following playback, AppleScript for artwork and controls.
        .target(
            name: "NexIslandMusicBridge",
            dependencies: ["NexIslandCore"]
        ),

        /// Open-Meteo weather adapter.
        .target(
            name: "NexIslandWeatherService",
            dependencies: ["NexIslandCore"]
        ),

        /// Launch at login (SMAppService), the global shortcut (Carbon), kernel
        /// metrics and the pasteboard.
        .target(
            name: "NexIslandSystem",
            dependencies: ["NexIslandCore"]
        ),

        /// Screen / notch discovery. Maps AppKit's NSScreen onto Core value types.
        .target(
            name: "NexIslandNotch",
            dependencies: ["NexIslandCore"]
        ),

        // MARK: Presentation

        /// SwiftUI shell: the island's own chrome and the `IslandModule` seam.
        /// Knows nothing about NSPanel and nothing about any individual feature.
        .target(
            name: "NexIslandShell",
            dependencies: ["NexIslandCore"]
        ),

        /// The floating AppKit panel. Hosts *any* SwiftUI content, so it does not
        /// depend on NexIslandShell — the app layer wires the two together.
        .target(
            name: "NexIslandWindow",
            dependencies: ["NexIslandCore", "NexIslandNotch"]
        ),

        // MARK: Features
        //
        // Each depends on Core (domain + ports) and Shell (the module seam) and
        // on no other feature, and on no infrastructure target: adapters are
        // injected by the app. That is what keeps them independently testable.

        .target(
            name: "NexIslandTodo",
            dependencies: ["NexIslandCore", "NexIslandShell"]
        ),
        .target(
            name: "NexIslandCalendar",
            dependencies: ["NexIslandCore", "NexIslandShell"]
        ),
        .target(
            name: "NexIslandPomodoro",
            dependencies: ["NexIslandCore", "NexIslandShell"]
        ),
        .target(
            name: "NexIslandMusic",
            dependencies: ["NexIslandCore", "NexIslandShell"]
        ),

        .target(name: "NexIslandWeather", dependencies: ["NexIslandCore", "NexIslandShell"]),
        .target(name: "NexIslandNotes", dependencies: ["NexIslandCore", "NexIslandShell"]),
        .target(name: "NexIslandSystemMonitor", dependencies: ["NexIslandCore", "NexIslandShell"]),
        .target(name: "NexIslandClipboard", dependencies: ["NexIslandCore", "NexIslandShell"]),
        /// Daily Summary + Focus Statistics. Reads other features' data through
        /// their ports, never through the features.
        .target(name: "NexIslandInsights", dependencies: ["NexIslandCore", "NexIslandShell"]),

        /// The settings window. Depends on Core only: it edits settings and
        /// talks to system ports, and never touches a feature.
        .target(
            name: "NexIslandSettings",
            dependencies: ["NexIslandCore"]
        ),

        // MARK: Application

        /// Entry point + composition root: the only place that knows every layer.
        .executableTarget(
            name: "NexIsland",
            dependencies: [
                "NexIslandCore",
                "NexIslandPersistence",
                "NexIslandNotifications",
                "NexIslandMusicBridge",
                "NexIslandSystem",
                "NexIslandNotch",
                "NexIslandShell",
                "NexIslandWindow",
                "NexIslandTodo",
                "NexIslandCalendar",
                "NexIslandPomodoro",
                "NexIslandMusic",
                "NexIslandSettings",
                "NexIslandWeatherService",
                "NexIslandWeather",
                "NexIslandNotes",
                "NexIslandSystemMonitor",
                "NexIslandClipboard",
                "NexIslandInsights"
            ]
        ),

        // MARK: Tests

        .testTarget(
            name: "NexIslandCoreTests",
            dependencies: ["NexIslandCore"]
        ),
        .testTarget(
            name: "NexIslandNotchTests",
            dependencies: ["NexIslandNotch", "NexIslandCore"]
        ),
        .testTarget(
            name: "NexIslandPersistenceTests",
            dependencies: ["NexIslandPersistence", "NexIslandCore"]
        ),
        .testTarget(
            name: "NexIslandWeatherServiceTests",
            dependencies: ["NexIslandWeatherService", "NexIslandCore"]
        ),
        .testTarget(
            name: "NexIslandSystemTests",
            dependencies: ["NexIslandSystem", "NexIslandCore"]
        ),
        .testTarget(
            name: "NexIslandMusicBridgeTests",
            dependencies: ["NexIslandMusicBridge", "NexIslandCore"]
        ),

        /// Drives the feature modules end to end against in-memory adapters,
        /// and renders their SwiftUI bodies, which no amount of pure-domain
        /// testing can do for you.
        .testTarget(
            name: "NexIslandFeatureTests",
            dependencies: [
                "NexIslandCore",
                "NexIslandShell",
                "NexIslandPersistence",
                "NexIslandTodo",
                "NexIslandCalendar",
                "NexIslandPomodoro",
                "NexIslandMusic",
                "NexIslandSettings",
                "NexIslandSystem",
                "NexIslandWeather",
                "NexIslandNotes",
                "NexIslandSystemMonitor",
                "NexIslandClipboard",
                "NexIslandInsights"
            ]
        )
    ]
)
