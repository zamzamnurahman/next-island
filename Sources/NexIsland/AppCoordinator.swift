import AppKit
import NexIslandCore
import NexIslandNotch
import NexIslandShell
import NexIslandWindow
import SwiftUI

/// Composition root.
///
/// The window layer and the presentation layer are deliberately unaware of each
/// other; this is the one place that knows both. Everything here is wiring:
/// no layout maths, no AppKit configuration, no view construction beyond the
/// root view.
@MainActor
final class AppCoordinator {

    private let metrics: IslandMetrics
    private let detector: ScreenNotchDetector
    private let windowController: NotchWindowController
    private let viewModel: IslandViewModel
    private var statusItem: StatusItemController?

    init(metrics: IslandMetrics = .default) {
        self.metrics = metrics
        self.detector = ScreenNotchDetector(strategy: .preferNotched, metrics: metrics)
        self.windowController = NotchWindowController(detector: detector, metrics: metrics)
        self.viewModel = IslandViewModel(metrics: metrics, theme: .dark)
    }

    func start() {
        wireIntent()
        wireWindowOutput()

        windowController.setContent(IslandRootView(viewModel: viewModel))
        windowController.start()

        // Seed the view model with whatever the window resolved at launch.
        viewModel.geometry = windowController.geometry
        viewModel.state = windowController.state

        statusItem = StatusItemController(
            onToggle: { [weak self] in self?.windowController.toggle() },
            onRedetect: { [weak self] in self?.windowController.refreshGeometry() }
        )

        if windowController.geometry == nil {
            IslandLog.app.error("Launched without resolvable display geometry")
        }
    }

    func stop() {
        windowController.stop()
        statusItem = nil
    }

    // MARK: Wiring

    /// User intent travelling out of the views and into the window.
    private func wireIntent() {
        viewModel.onToggle = { [weak self] in
            self?.windowController.toggle()
        }
        viewModel.onCollapse = { [weak self] in
            self?.windowController.setState(.compact)
        }
        viewModel.onRedetectDisplay = { [weak self] in
            self?.windowController.refreshGeometry()
        }
        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    /// Window state travelling back into the views.
    private func wireWindowOutput() {
        windowController.onStateChange = { [weak self] state in
            // The island view animates on a change of this value, so a plain
            // assignment is all that is needed here.
            self?.viewModel.state = state
        }
        windowController.onGeometryChange = { [weak self] geometry in
            self?.viewModel.geometry = geometry
        }
    }
}
