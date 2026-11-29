import Foundation

/// Accent colours a user can pick. Stored by name, so a palette tweak never
/// invalidates a saved choice.
public enum AccentChoice: String, CaseIterable, Codable, Sendable {
    case blue, purple, pink, orange, green, teal

    public var title: String { rawValue.capitalized }

    /// sRGB components.
    public var components: (red: Double, green: Double, blue: Double) {
        switch self {
        case .blue: (0.42, 0.73, 1.00)
        case .purple: (0.72, 0.60, 1.00)
        case .pink: (1.00, 0.50, 0.72)
        case .orange: (1.00, 0.65, 0.32)
        case .green: (0.45, 0.88, 0.55)
        case .teal: (0.35, 0.86, 0.86)
        }
    }
}

/// The global shortcut that toggles the island.
///
/// A short list of presets rather than a free-form recorder: every preset is
/// known not to collide with a standard macOS shortcut, which a recorder cannot
/// promise.
public enum HotKeyPreset: String, CaseIterable, Codable, Sendable {
    case off
    case optionCommandI
    case controlOptionSpace
    case optionCommandN
    case controlCommandJ

    public var title: String {
        switch self {
        case .off: "None"
        case .optionCommandI: "⌥⌘I"
        case .controlOptionSpace: "⌃⌥Space"
        case .optionCommandN: "⌥⌘N"
        case .controlCommandJ: "⌃⌘J"
        }
    }

    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let command = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let control = Modifiers(rawValue: 1 << 2)
        public static let shift = Modifiers(rawValue: 1 << 3)
    }

    /// Virtual key code (`kVK_*`) and modifiers, or `nil` for `.off`.
    public var binding: (keyCode: UInt32, modifiers: Modifiers)? {
        switch self {
        case .off: nil
        case .optionCommandI: (34, [.option, .command])
        case .controlOptionSpace: (49, [.control, .option])
        case .optionCommandN: (45, [.option, .command])
        case .controlCommandJ: (38, [.control, .command])
        }
    }
}

/// Fixed identifiers for the alerts NexIsland can raise, so settings can gate
/// them by category without features knowing settings exist.
public enum IslandNotificationID {
    public static let pomodoroPhaseComplete = "nexisland.pomodoro.phaseComplete"
    public static let calendarNextEvent = "nexisland.calendar.nextEvent"

    static let pomodoroPrefix = "nexisland.pomodoro."
    static let calendarPrefix = "nexisland.calendar."
}

/// Everything the user can customise.
///
/// Decoding is tolerant by design: every field has a default and a missing or
/// unreadable field falls back to it, so a settings blob from an older build —
/// or a newer one — never resets *everything*.
public struct IslandSettings: Equatable, Codable, Sendable {

    public var surface: IslandTheme.Surface
    public var accent: AccentChoice

    /// Preferred module order by id. Modules not listed keep their
    /// registration order after the listed ones.
    public var moduleOrder: [String]
    public var hiddenModules: Set<String>

    public var hotKey: HotKeyPreset

    /// Open the island by resting the pointer on it.
    public var openOnHover: Bool

    public var pomodoroAlerts: Bool
    public var calendarReminders: Bool
    public var reminderLeadMinutes: Int

    public static let reminderLeadOptions = [1, 2, 5, 10, 15, 30]

    public init(
        surface: IslandTheme.Surface = .dark,
        accent: AccentChoice = .blue,
        moduleOrder: [String] = [],
        hiddenModules: Set<String> = [],
        hotKey: HotKeyPreset = .optionCommandI,
        openOnHover: Bool = true,
        pomodoroAlerts: Bool = true,
        calendarReminders: Bool = true,
        reminderLeadMinutes: Int = 5
    ) {
        self.surface = surface
        self.accent = accent
        self.moduleOrder = moduleOrder
        self.hiddenModules = hiddenModules
        self.hotKey = hotKey
        self.openOnHover = openOnHover
        self.pomodoroAlerts = pomodoroAlerts
        self.calendarReminders = calendarReminders
        self.reminderLeadMinutes = max(1, reminderLeadMinutes)
    }

    public static let `default` = IslandSettings()

    private enum CodingKeys: String, CodingKey {
        case surface, accent, moduleOrder, hiddenModules, hotKey, openOnHover
        case pomodoroAlerts, calendarReminders, reminderLeadMinutes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = IslandSettings.default

        func value<T: Decodable>(_ type: T.Type, _ key: CodingKeys, _ defaultValue: T) -> T {
            (try? container.decodeIfPresent(type, forKey: key)) ?? defaultValue
        }

        self.init(
            surface: value(IslandTheme.Surface.self, .surface, fallback.surface),
            accent: value(AccentChoice.self, .accent, fallback.accent),
            moduleOrder: value([String].self, .moduleOrder, fallback.moduleOrder),
            hiddenModules: value(Set<String>.self, .hiddenModules, fallback.hiddenModules),
            hotKey: value(HotKeyPreset.self, .hotKey, fallback.hotKey),
            openOnHover: value(Bool.self, .openOnHover, fallback.openOnHover),
            pomodoroAlerts: value(Bool.self, .pomodoroAlerts, fallback.pomodoroAlerts),
            calendarReminders: value(Bool.self, .calendarReminders, fallback.calendarReminders),
            reminderLeadMinutes: value(Int.self, .reminderLeadMinutes, fallback.reminderLeadMinutes)
        )
    }

    /// Whether an alert with this identifier may be shown.
    public func allowsNotification(id: String) -> Bool {
        if id.hasPrefix(IslandNotificationID.pomodoroPrefix) { return pomodoroAlerts }
        if id.hasPrefix(IslandNotificationID.calendarPrefix) { return calendarReminders }
        return true
    }

    public var theme: IslandTheme {
        IslandTheme.make(surface: surface, accent: accent)
    }
}

/// Pure module ordering and visibility rules.
public enum ModuleArrangement {

    /// `available` reordered by `preferred`; ids only in `available` keep their
    /// relative order after the preferred ones; ids only in `preferred` — a
    /// module that no longer exists — are dropped.
    public static func ordered(_ available: [String], preferred: [String]) -> [String] {
        let availableSet = Set(available)
        var seen = Set<String>()
        var result: [String] = []
        for id in preferred where availableSet.contains(id) && seen.insert(id).inserted {
            result.append(id)
        }
        for id in available where seen.insert(id).inserted {
            result.append(id)
        }
        return result
    }

    public static func visible(_ available: [String], preferred: [String], hidden: Set<String>) -> [String] {
        ordered(available, preferred: preferred).filter { !hidden.contains($0) }
    }

    /// Moves `id` by `offset` positions, clamped to the ends.
    public static func moving(_ id: String, by offset: Int, in order: [String]) -> [String] {
        guard let index = order.firstIndex(of: id) else { return order }
        var result = order
        result.remove(at: index)
        let target = min(max(0, index + offset), result.count)
        result.insert(id, at: target)
        return result
    }

    /// Hiding is refused when it would leave the dashboard with nothing.
    public static func canHide(_ id: String, available: [String], hidden: Set<String>) -> Bool {
        let remaining = available.filter { !hidden.contains($0) && $0 != id }
        return !remaining.isEmpty
    }
}
