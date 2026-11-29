import Foundation
import NexIslandCore
import Observation

/// A module as the settings screen sees it: a name and an icon, nothing more.
public struct ModuleDescriptor: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String

    public init(id: String, title: String, systemImage: String) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
    }
}

/// Presentation state for the settings window.
///
/// Every edit goes through `update`, which persists the new value and hands it
/// to the app to apply. Nothing waits for a Save button: macOS settings apply
/// as they change, and an island that only restyles on Save would feel broken.
@MainActor
@Observable
public final class SettingsViewModel {

    public private(set) var settings: IslandSettings
    public private(set) var launchAtLogin: LaunchAtLoginState
    public private(set) var hotKeyRegistered = true
    public private(set) var errorMessage: String?

    public let modules: [ModuleDescriptor]

    private let preferences: any PreferencesStoring
    private let launchController: any LaunchAtLoginControlling
    private let onChange: (IslandSettings) -> Bool

    /// - Parameter onChange: Applies a new value. Returns `false` when the
    ///   global shortcut could not be registered.
    public init(
        modules: [ModuleDescriptor],
        preferences: any PreferencesStoring,
        launchController: any LaunchAtLoginControlling,
        onChange: @escaping (IslandSettings) -> Bool
    ) {
        self.modules = modules
        self.preferences = preferences
        self.launchController = launchController
        self.onChange = onChange
        self.settings = preferences.islandSettings
        self.launchAtLogin = launchController.state
    }

    // MARK: Generic edit

    public func update(_ transform: (inout IslandSettings) -> Void) {
        var next = settings
        transform(&next)
        guard next != settings else { return }
        settings = next
        preferences.islandSettings = next
        hotKeyRegistered = onChange(next)
    }

    // MARK: Modules

    public var orderedModules: [ModuleDescriptor] {
        let ids = ModuleArrangement.ordered(modules.map(\.id), preferred: settings.moduleOrder)
        return ids.compactMap { id in modules.first { $0.id == id } }
    }

    public func isVisible(_ id: String) -> Bool { !settings.hiddenModules.contains(id) }

    public func canHide(_ id: String) -> Bool {
        ModuleArrangement.canHide(id, available: modules.map(\.id), hidden: settings.hiddenModules)
    }

    public func setVisible(_ id: String, _ visible: Bool) {
        if !visible, !canHide(id) { return }
        update { settings in
            if visible { settings.hiddenModules.remove(id) } else { settings.hiddenModules.insert(id) }
        }
    }

    public func move(_ id: String, by offset: Int) {
        let current = orderedModules.map(\.id)
        update { $0.moduleOrder = ModuleArrangement.moving(id, by: offset, in: current) }
    }

    public func canMove(_ id: String, by offset: Int) -> Bool {
        let current = orderedModules.map(\.id)
        guard let index = current.firstIndex(of: id) else { return false }
        let target = index + offset
        return target >= 0 && target < current.count
    }

    public func resetToDefaults() {
        update { $0 = .default }
    }

    // MARK: Launch at login

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchController.setEnabled(enabled)
            errorMessage = nil
        } catch {
            errorMessage = "Could not change launch at login: \(error.localizedDescription)"
        }
        launchAtLogin = launchController.state
    }

    public func refreshSystemState() {
        launchController.refresh()
        launchAtLogin = launchController.state
    }

    public func dismissError() { errorMessage = nil }
}
