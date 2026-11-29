import AppKit
import SwiftUI

/// Owns the settings window.
///
/// Created lazily and kept, so reopening restores where it was. NexIsland is an
/// accessory app, so opening it has to activate the app explicitly — otherwise
/// the window appears behind whatever the user was using.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {

    private var window: NSWindow?
    private let makeContent: () -> AnyView

    init(makeContent: @escaping () -> AnyView) {
        self.makeContent = makeContent
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "NexIsland Settings"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: makeContent())
            window.setContentSize(NSSize(width: 520, height: 620))
            window.contentMinSize = NSSize(width: 480, height: 480)
            window.center()
            window.setFrameAutosaveName("NexIslandSettings")
            window.delegate = self
            self.window = window
        }

        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
