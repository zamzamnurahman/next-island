import AppKit
import NexIslandCore
import NexIslandNotch
import SwiftUI

/// Owns the floating panel: where it sits, which state it is in, and the three
/// ways it can be collapsed (Escape, a click outside, or a toggle).
///
/// It deliberately knows nothing about the island's *content* — it hosts any
/// SwiftUI view handed to it, so the presentation layer and the window layer
/// stay independently maintainable.
///
/// ## Why the window is resized in two steps
/// Animating an `NSWindow` frame every display refresh is visibly janky. So the
/// window jumps to its final size *before* an expansion animates, and shrinks
/// back only *after* a collapse animation has finished. The content inside
/// animates with a SwiftUI spring, and because the surrounding window is
/// transparent, the jump is invisible.
@MainActor
public final class NotchWindowController: NSObject {

    // MARK: Observable output

    public private(set) var state: IslandState = .compact
    public private(set) var geometry: NotchGeometry?

    /// Called whenever the state changes, so the presentation layer can animate.
    public var onStateChange: ((IslandState) -> Void)?

    /// Called whenever the island moves to a different display or the display
    /// configuration changes.
    public var onGeometryChange: ((NotchGeometry) -> Void)?

    // MARK: Dependencies

    public var metrics: IslandMetrics
    private let detector: any NotchDetecting
    private let panel: NotchPanel

    // MARK: State

    private var hostingView: NSHostingView<AnyView>?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var collapseTask: Task<Void, Never>?

    private static let escapeKeyCode: UInt16 = 53

    public init(detector: any NotchDetecting, metrics: IslandMetrics = .default) {
        self.detector = detector
        self.metrics = metrics
        self.panel = NotchPanel(
            initialFrame: NSRect(x: 0, y: 0, width: metrics.syntheticAnchorWidth, height: metrics.syntheticAnchorHeight)
        )
        super.init()
        panel.onCancel = { [weak self] in
            self?.setState(.compact)
        }
    }

    // MARK: Lifecycle

    /// Installs the content, positions the panel and starts listening.
    public func start() {
        refreshGeometry()
        panel.orderFrontRegardless()
        installEventMonitors()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        IslandLog.window.info("Notch panel started in \(self.state.rawValue, privacy: .public) state")
    }

    /// Tears down monitors and observers. Not called in normal operation; the
    /// island lives for as long as the app does.
    public func stop() {
        collapseTask?.cancel()
        collapseTask = nil
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localKeyMonitor { NSEvent.removeMonitor(localKeyMonitor) }
        globalMouseMonitor = nil
        localKeyMonitor = nil
        NotificationCenter.default.removeObserver(self)
        panel.orderOut(nil)
    }

    /// Hosts the island's SwiftUI content inside the panel.
    public func setContent<Content: View>(_ content: Content) {
        let hosting = NSHostingView(rootView: AnyView(content))
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        hostingView = hosting
    }

    // MARK: State transitions

    public func toggle() {
        setState(state.toggled)
    }

    public func setState(_ newState: IslandState, animated: Bool = true) {
        guard newState != state else { return }
        guard let geometry else {
            IslandLog.window.error("Refusing state change: no display geometry resolved")
            return
        }

        collapseTask?.cancel()
        collapseTask = nil
        state = newState

        switch newState {
        case .expanded:
            // Grow the window first; the content animates inside it.
            panel.setFrame(
                PanelLayout.panelFrame(for: .expanded, geometry: geometry, metrics: metrics),
                display: true
            )
            panel.isKeyEligible = true
            panel.makeKeyAndOrderFront(nil)

            // The dashboard has text fields, so it genuinely needs the
            // keyboard. A non-activating panel normally takes key focus
            // without disturbing the foreground app; if it did not — the
            // expansion came from somewhere other than a click on the island —
            // fall back to activating, rather than leaving a dashboard that
            // cannot be typed into.
            if metrics.activatesAppOnExpand || !panel.isKeyWindow {
                NSApp.activate()
                panel.makeKeyAndOrderFront(nil)
            }

            onStateChange?(newState)

        case .compact:
            panel.isKeyEligible = false
            onStateChange?(newState)
            scheduleShrink(animated: animated)
        }
    }

    /// Shrinks the window back to the compact bar once the collapse animation
    /// has had time to play out. Cancelled if the user re-expands mid-flight.
    private func scheduleShrink(animated: Bool) {
        let delay = animated ? metrics.collapseAnimationDuration : 0
        collapseTask = Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard
                let self,
                !Task.isCancelled,
                self.state == .compact,
                let geometry = self.geometry
            else { return }

            self.panel.setFrame(
                PanelLayout.panelFrame(for: .compact, geometry: geometry, metrics: self.metrics),
                display: true
            )
        }
    }

    // MARK: Geometry

    /// Re-detects the target display and repositions the panel.
    public func refreshGeometry() {
        guard let resolved = detector.currentGeometry() else { return }
        let changed = resolved != geometry
        geometry = resolved
        if changed {
            onGeometryChange?(resolved)
        }
        panel.setFrame(
            PanelLayout.panelFrame(for: state, geometry: resolved, metrics: metrics),
            display: true
        )
    }

    @objc private func screenParametersChanged() {
        IslandLog.window.info("Display configuration changed — re-resolving island geometry")
        refreshGeometry()
    }

    // MARK: Event monitors

    private func installEventMonitors() {
        // Global mouse monitors need no accessibility permission, and only
        // report events delivered to *other* applications — so anything seen
        // here happened outside the island.
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleClickOutside()
            }
        }

        // Escape. `cancelOperation(_:)` covers the case where the panel is key;
        // this covers the rest of the app's event stream.
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            // `NSEvent` is explicitly non-Sendable, so only the decision crosses
            // back out of the main actor — never the event itself.
            let handled = MainActor.assumeIsolated {
                self?.handleKeyDown(event) ?? false
            }
            return handled ? nil : event
        }
    }

    private func handleClickOutside() {
        guard state.isExpanded else { return }
        // `mouseLocation` is in global screen coordinates, which is what the
        // panel frame is expressed in.
        guard !panel.frame.contains(NSEvent.mouseLocation) else { return }
        setState(.compact)
    }

    /// Returns `true` when the island consumed the key press.
    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard state.isExpanded, event.keyCode == Self.escapeKeyCode else { return false }
        setState(.compact)
        return true
    }
}
