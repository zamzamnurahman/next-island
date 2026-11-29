import NexIslandCore
import SwiftUI

private struct IslandThemeKey: EnvironmentKey {
    static let defaultValue: IslandTheme = .dark
}

public extension EnvironmentValues {
    /// The island's colour tokens.
    ///
    /// Passed through the environment rather than through every module's
    /// initialiser: a feature should be able to match the island's appearance
    /// without taking a dependency on who configured it.
    var islandTheme: IslandTheme {
        get { self[IslandThemeKey.self] }
        set { self[IslandThemeKey.self] = newValue }
    }
}

public extension View {
    func islandTheme(_ theme: IslandTheme) -> some View {
        environment(\.islandTheme, theme)
    }
}
