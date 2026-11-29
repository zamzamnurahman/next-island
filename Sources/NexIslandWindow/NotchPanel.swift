import AppKit
import NexIslandCore

/// The floating window that stands in for the notch.
///
/// macOS exposes no API to draw inside Apple's own notch UI, so NexIsland owns
/// a borderless panel positioned over that area instead. Three choices matter:
///
/// - `.nonactivatingPanel` keeps the foreground app active, so clicking the
///   island never interrupts what the user was doing — while still allowing the
///   panel to take key focus for Escape and, later, text entry.
/// - A level above the main menu bar lets the island overlap the menu bar row.
/// - `canBecomeKey` is gated on `isKeyEligible` so the compact bar never steals
///   the keyboard; only the expanded dashboard does.
@MainActor
public final class NotchPanel: NSPanel {

    /// Set by the controller: only the expanded state accepts key focus.
    public var isKeyEligible: Bool = false {
        didSet {
            guard oldValue != isKeyEligible, !isKeyEligible, isKeyWindow else { return }
            resignKeyFocus()
        }
    }

    /// Invoked when the user presses Escape while the panel is key.
    public var onCancel: (() -> Void)?

    public override var canBecomeKey: Bool { isKeyEligible }
    public override var canBecomeMain: Bool { false }

    public convenience init(initialFrame: NSRect) {
        self.init(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configure()
    }

    private func configure() {
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        animationBehavior = .none
        ignoresMouseEvents = false

        // Above the menu bar (level 24) but below system pop-up menus, so an
        // open menu still draws over the island.
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)

        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
    }

    public override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    private func resignKeyFocus() {
        // Hand key status back rather than leaving a non-interactive bar focused.
        orderFrontRegardless()
    }
}
