import NexIslandCore
import Observation
import SwiftUI

/// The seam every productivity feature plugs into.
///
/// A module owns its own state and views and knows nothing about the notch, the
/// panel, or any other module. The dashboard renders `expandedContent()` for the
/// selected module; the compact bar renders whichever accessories exist.
@MainActor
public protocol IslandModule: AnyObject {

    /// Stable identifier, also used for tab selection and persistence.
    var id: String { get }

    /// Display name, shown in the dashboard tab bar.
    var title: String { get }

    /// SF Symbol used in the tab bar.
    var systemImage: String { get }

    /// Ordering for the compact bar, highest first. Time-critical modules claim
    /// the limited space beside the notch ahead of informational ones.
    var compactAccessoryPriority: Int { get }

    /// A glanceable accessory for the compact bar, or `nil` when the module has
    /// nothing worth reporting right now.
    func compactAccessory() -> AnyView?

    /// The module's dashboard surface.
    func expandedContent() -> AnyView
}

public extension IslandModule {
    var compactAccessoryPriority: Int { 0 }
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

    public func module(id: String) -> (any IslandModule)? {
        modules.first { $0.id == id }
    }

    /// Modules in the order the compact bar should show them.
    public var compactOrder: [any IslandModule] {
        modules.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.compactAccessoryPriority != rhs.element.compactAccessoryPriority {
                    return lhs.element.compactAccessoryPriority > rhs.element.compactAccessoryPriority
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    public var isEmpty: Bool { modules.isEmpty }
}
