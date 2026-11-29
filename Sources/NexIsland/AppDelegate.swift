import AppKit
import NexIslandCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var coordinator: AppCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let coordinator = AppCoordinator()
        coordinator.start()
        self.coordinator = coordinator
        IslandLog.app.info("NexIsland launched")
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
    }

    /// No windows to restore; the island is rebuilt from display geometry.
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
