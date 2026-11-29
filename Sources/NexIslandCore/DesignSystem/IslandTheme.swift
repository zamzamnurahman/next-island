import SwiftUI

/// Colour and material tokens.
///
/// Dark is the initial default per the design guidelines: on a notched Mac the
/// surface has to read as a continuation of the black bezel. `adaptive` follows
/// the system appearance and is what Phase 4 exposes as a user choice.
public struct IslandTheme: Equatable, Sendable {

    public enum Surface: String, Sendable {
        case dark
        case adaptive
    }

    public var surface: Surface
    public var accent: Color
    public var textPrimary: Color
    public var textSecondary: Color
    public var hairline: Color

    public init(
        surface: Surface = .dark,
        accent: Color = Color(red: 0.42, green: 0.73, blue: 1.0),
        textPrimary: Color = .white,
        textSecondary: Color = Color.white.opacity(0.58),
        hairline: Color = Color.white.opacity(0.10)
    ) {
        self.surface = surface
        self.accent = accent
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.hairline = hairline
    }

    public static let dark = IslandTheme()

    public static let adaptive = IslandTheme(
        surface: .adaptive,
        textPrimary: .primary,
        textSecondary: .secondary,
        hairline: Color.primary.opacity(0.10)
    )

    public var surfaceFill: Color {
        switch surface {
        case .dark: Color.black.opacity(0.94)
        case .adaptive: Color(nsColor: .windowBackgroundColor).opacity(0.94)
        }
    }
}
