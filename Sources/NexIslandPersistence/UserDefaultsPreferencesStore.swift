import Foundation
import NexIslandCore

/// `UserDefaults` implementation of `PreferencesStoring`.
///
/// Scalars and one small JSON blob per key. A database round-trip for "which
/// tab was open" would be the wrong trade, and these values are read on every
/// launch and written on most interactions.
@MainActor
public final class UserDefaultsPreferencesStore: PreferencesStoring {

    private enum Key {
        static let pomodoroConfiguration = "pomodoro.configuration"
        static let activePomodoroSession = "pomodoro.activeSession"
        static let selectedModuleID = "dashboard.selectedModuleID"
        static let todoFilter = "todo.filter"
        static let islandSettings = "island.settings"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: PreferencesStoring

    public var pomodoroConfiguration: PomodoroConfiguration {
        get { decode(PomodoroConfiguration.self, forKey: Key.pomodoroConfiguration) ?? .default }
        set { encode(newValue, forKey: Key.pomodoroConfiguration) }
    }

    public var activePomodoroSession: PomodoroSession? {
        get { decode(PomodoroSession.self, forKey: Key.activePomodoroSession) }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: Key.activePomodoroSession)
                return
            }
            encode(newValue, forKey: Key.activePomodoroSession)
        }
    }

    public var selectedModuleID: String? {
        get { defaults.string(forKey: Key.selectedModuleID) }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: Key.selectedModuleID)
                return
            }
            defaults.set(newValue, forKey: Key.selectedModuleID)
        }
    }

    public var todoFilter: TodoFilter {
        get {
            guard
                let raw = defaults.string(forKey: Key.todoFilter),
                let filter = TodoFilter(rawValue: raw)
            else { return .today }
            return filter
        }
        set { defaults.set(newValue.rawValue, forKey: Key.todoFilter) }
    }

    public var islandSettings: IslandSettings {
        get { decode(IslandSettings.self, forKey: Key.islandSettings) ?? .default }
        set { encode(newValue, forKey: Key.islandSettings) }
    }

    public func codableValue<Value: Codable>(_ type: Value.Type, forKey key: String) -> Value? {
        decode(type, forKey: "feature." + key)
    }

    public func setCodableValue<Value: Codable>(_ value: Value?, forKey key: String) {
        guard let value else {
            defaults.removeObject(forKey: "feature." + key)
            return
        }
        encode(value, forKey: "feature." + key)
    }

    // MARK: Coding

    private func decode<Value: Decodable>(_ type: Value.Type, forKey key: String) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try decoder.decode(type, from: data)
        } catch {
            // A value written by an older build that no longer decodes is
            // dropped rather than crashing the app on launch.
            IslandLog.app.error("Discarding unreadable preference \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
            defaults.removeObject(forKey: key)
            return nil
        }
    }

    private func encode<Value: Encodable>(_ value: Value, forKey key: String) {
        do {
            defaults.set(try encoder.encode(value), forKey: key)
        } catch {
            IslandLog.app.error("Could not store preference \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
