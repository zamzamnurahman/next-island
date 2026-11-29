import SwiftUI

/// Colour and material tokens.
///
/// Dark is the initial default per the design guidelines: on a notched Mac the
/// surface has to read as a continuation of the black bezel. `adaptive` follows
/// the system appearance and is what Phase 4 exposes as a user choice.
public struct IslandTheme: Equatable, Sendable {

    public enum Surface: String, CaseIterable, Codable, Sendable {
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

    /// Builds the theme for a stored choice.
    public static func make(surface: Surface, accent: AccentChoice) -> IslandTheme {
        let base: IslandTheme = surface == .dark ? .dark : .adaptive
        var theme = base
        let c = accent.components
        theme.accent = Color(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: 1)
        return theme
    }

    /// Low-contrast fill for controls and cards. Translucent white on the dark
    /// surface; on the adaptive one it follows the system appearance, so the
    /// same views stay legible in light mode.
    public func fill(_ opacity: Double) -> Color {
        switch surface {
        case .dark: Color.white.opacity(opacity)
        case .adaptive: Color.primary.opacity(opacity)
        }
    }

    public var surfaceFill: Color {
        switch surface {
        case .dark: Color.black.opacity(0.94)
        case .adaptive: Color(nsColor: .windowBackgroundColor).opacity(0.94)
        }
    }
}
