import AppKit

/// Menu bar entry point.
///
/// Required rather than decorative: NexIsland runs without a Dock icon, so this
/// is the only way to quit it — and on a Mac without a notch, where the island
/// sits below the menu bar instead of in it, it is the most reliable way to open
/// the dashboard.
@MainActor
final class StatusItemController: NSObject {

    private let item: NSStatusItem
    private let onToggle: () -> Void
    private let onRedetect: () -> Void
    private let onSettings: () -> Void

    init(
        onToggle: @escaping () -> Void,
        onRedetect: @escaping () -> Void,
        onSettings: @escaping () -> Void
    ) {
        self.onToggle = onToggle
        self.onRedetect = onRedetect
        self.onSettings = onSettings
        self.item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        configure()
    }

    private func configure() {
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.topthird.inset.filled",
            accessibilityDescription: "NexIsland"
        )
        item.button?.toolTip = "NexIsland"

        let menu = NSMenu()
        menu.addItem(menuItem(title: "Open NexIsland", action: #selector(toggleIsland)))
        menu.addItem(menuItem(title: "Re-detect Display", action: #selector(redetectDisplay)))
        menu.addItem(.separator())
        menu.addItem(menuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(menuItem(title: "Quit NexIsland", action: #selector(quit), keyEquivalent: "q"))
        item.menu = menu
    }

    private func menuItem(title: String, action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        menuItem.target = self
        return menuItem
    }

    @objc private func toggleIsland() { onToggle() }
    @objc private func redetectDisplay() { onRedetect() }
    @objc private func openSettings() { onSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
