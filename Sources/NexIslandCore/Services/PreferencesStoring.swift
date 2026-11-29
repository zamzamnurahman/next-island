import Foundation

/// Small, scalar user state: timer configuration, the live timer, the selected
/// dashboard tab.
///
/// Deliberately separate from `TodoTaskStoring`: these are single values read on
/// every launch and written on most interactions, where a key-value store is
/// both simpler and faster than a database round-trip.
@MainActor
public protocol PreferencesStoring: AnyObject {

    var pomodoroConfiguration: PomodoroConfiguration { get set }

    /// The in-flight timer, so a running Pomodoro survives a relaunch.
    var activePomodoroSession: PomodoroSession? { get set }

    /// Which module the expanded dashboard was last showing.
    var selectedModuleID: String? { get set }

    /// Last used task filter.
    var todoFilter: TodoFilter { get set }

    /// Appearance, module layout, shortcut and alert preferences.
    var islandSettings: IslandSettings { get set }

    /// Small per-feature values (a chosen city, a switch), under a namespaced
    /// key such as `weather.location`. Lets a new feature persist a scalar
    /// without widening this protocol each time.
    func codableValue<Value: Codable>(_ type: Value.Type, forKey key: String) -> Value?
    func setCodableValue<Value: Codable>(_ value: Value?, forKey key: String)
}
