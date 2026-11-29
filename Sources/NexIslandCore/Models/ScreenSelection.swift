import Foundation

/// Picks the display the island should live on.
///
/// Pure, so the choice can be unit tested with synthetic snapshots.
public enum ScreenSelection {

    public enum Strategy: String, CaseIterable, Sendable {
        /// Prefer a display with a real notch, then the built-in panel, then the first.
        case preferNotched
        /// Always use the built-in panel when present.
        case builtIn
        /// Always use the first display (the one carrying the menu bar).
        case primary
    }

    public static func choose(
        from screens: [ScreenSnapshot],
        strategy: Strategy = .preferNotched,
        metrics: IslandMetrics = .default
    ) -> ScreenSnapshot? {
        guard !screens.isEmpty else { return nil }

        switch strategy {
        case .preferNotched:
            if let notched = screens.first(where: {
                NotchGeometryResolver.hardwareNotchRect(for: $0, metrics: metrics) != nil
            }) {
                return notched
            }
            return screens.first(where: \.isBuiltIn) ?? screens.first

        case .builtIn:
            return screens.first(where: \.isBuiltIn) ?? screens.first

        case .primary:
            return screens.first
        }
    }
}
