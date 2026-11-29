import AppKit

// NexIsland is a background companion: no Dock icon, no main window, no menu
// bar of its own. `.accessory` is what `LSUIElement` gives a bundled build, set
// here as well so `swift run` behaves the same as the packaged app.
let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()
