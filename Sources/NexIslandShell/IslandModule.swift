import NexIslandCore
import Observation
import SwiftUI

/// The seam every productivity feature plugs into.
///
/// Phase 1 ships the seam, not the features: Todo, Calendar, Pomodoro and Music
/// each become an `IslandModule` in later phases, which is what keeps them from
/// having to know anything about the notch, the panel, or each other.
@MainActor
public protocol IslandModule: AnyObject {

    /// Stable identifier, also used for ordering and persistence.
    var id: String { get }

    /// Display name, shown in the expanded dashboard and in settings.
    var title: String { get }

    /// SF Symbol used in compact chrome and settings.
    var systemImage: String { get }

    /// A glanceable accessory for the compact bar, or `nil` when the module has
    /// nothing worth reporting right now.
    func compactAccessory() -> AnyView?

    /// The module's dashboard surface.
    func expandedContent() -> AnyView
}

public extension IslandModule {
    func compactAccessory() -> AnyView? { nil }
}

/// Ordered collection of registered modules.
@MainActor
@Observable
public final class IslandModuleRegistry {

    public private(set) var modules: [any IslandModule] = []

    public init(modules: [any IslandModule] = []) {
        self.modules = modules
    }

    public func register(_ module: any IslandModule) {
        guard !modules.contains(where: { $0.id == module.id }) else { return }
        modules.append(module)
    }

    public func unregister(id: String) {
        modules.removeAll { $0.id == id }
    }

    public var isEmpty: Bool { modules.isEmpty }
}
