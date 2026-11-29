import CoreGraphics
import NexIslandCore
import Observation
import SwiftUI

/// Presentation state for the island.
///
/// Holds no business logic and performs no AppKit work: the window layer pushes
/// state and geometry in, the view reads derived values out, and user intent
/// leaves through the callbacks. That is what lets the same views run in a
/// preview with a synthetic geometry.
@MainActor
@Observable
public final class IslandViewModel {

    // MARK: Inputs

    public var state: IslandState = .compact
    public var geometry: NotchGeometry?
    public var metrics: IslandMetrics
    public var theme: IslandTheme
    public var isHovering: Bool = false

    /// Registered productivity modules.
    public let modules: IslandModuleRegistry

    /// Which module the dashboard is showing. `nil` falls back to the first
    /// registered module, so a stored id from a build that had more modules
    /// cannot leave the dashboard blank.
    public var selectedModuleID: String?

    /// Preferred tab order and hidden modules, from settings.
    public var moduleOrder: [String] = []
    public var hiddenModuleIDs: Set<String> = []

    // MARK: Intent

    public var onToggle: (() -> Void)?
    public var onCollapse: (() -> Void)?
    public var onRedetectDisplay: (() -> Void)?
    public var onQuit: (() -> Void)?

    /// Fired when the user picks a dashboard tab, so the choice can be stored.
    public var onSelectModule: ((String) -> Void)?

    public var onOpenSettings: (() -> Void)?

    public init(
        metrics: IslandMetrics = .default,
        theme: IslandTheme = .dark,
        modules: IslandModuleRegistry = IslandModuleRegistry(),
        selectedModuleID: String? = nil
    ) {
        self.metrics = metrics
        self.theme = theme
        self.modules = modules
        self.selectedModuleID = selectedModuleID
    }

    // MARK: Module selection

    /// Modules shown in the dashboard, in the user's order.
    public var visibleModules: [any IslandModule] {
        let ids = ModuleArrangement.visible(
            modules.modules.map(\.id),
            preferred: moduleOrder,
            hidden: hiddenModuleIDs
        )
        return ids.compactMap { modules.module(id: $0) }
    }

    /// The module whose content the dashboard should render.
    public var selectedModule: (any IslandModule)? {
        let visible = visibleModules
        if let selectedModuleID, let module = visible.first(where: { $0.id == selectedModuleID }) {
            return module
        }
        return visible.first
    }

    public func selectModule(id: String) {
        guard selectedModuleID != id else { return }
        selectedModuleID = id
        onSelectModule?(id)
    }

    /// Accessories to show beside the notch, highest priority first and capped
    /// to what the shoulders can actually fit.
    public func compactAccessories(limit: Int = 2) -> [(id: String, view: AnyView)] {
        modules.compactOrder
            .filter { !hiddenModuleIDs.contains($0.id) }
            .compactMap { module in
                module.compactAccessory().map { (id: module.id, view: $0) }
            }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: Derived layout

    /// Size of the island surface, in step with the panel frame.
    public var cardSize: CGSize {
        guard let geometry else {
            return CGSize(
                width: state.isExpanded ? metrics.expandedWidth : metrics.syntheticAnchorWidth,
                height: state.isExpanded ? metrics.expandedHeight : metrics.syntheticAnchorHeight
            )
        }
        return PanelLayout.panelSize(for: state, geometry: geometry, metrics: metrics)
    }

    /// Dead space the compact layout must leave for the physical notch.
    public var reservedNotchWidth: CGFloat {
        guard let geometry, !state.isExpanded else { return 0 }
        return PanelLayout.reservedNotchWidth(for: geometry)
    }

    /// On a notched Mac the island grows out of the top edge, so only the bottom
    /// corners are rounded. The fallback pill is rounded all round.
    public var roundsTopCorners: Bool {
        guard let geometry else { return true }
        return !geometry.hasHardwareNotch
    }

    public var cornerRadius: CGFloat {
        state.isExpanded ? metrics.expandedCornerRadius : metrics.compactCornerRadius
    }

    public var displaySummary: String {
        geometry?.diagnosticSummary ?? "Resolving display…"
    }

    public var hasHardwareNotch: Bool {
        geometry?.hasHardwareNotch ?? false
    }

    // MARK: Actions

    public func toggle() { onToggle?() }
    public func collapse() { onCollapse?() }
}
