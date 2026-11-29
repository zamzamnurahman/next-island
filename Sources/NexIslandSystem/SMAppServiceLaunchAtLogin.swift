import Foundation
import NexIslandCore
import ServiceManagement

/// Launch at login through `SMAppService.mainApp`.
///
/// The modern API: no helper app, no login-item plist, and the user sees and
/// controls the entry in System Settings › General › Login Items. It needs a
/// real `.app` bundle, so an unbundled `swift run` binary reports itself
/// unavailable instead of registering something meaningless.
@MainActor
public final class SMAppServiceLaunchAtLogin: LaunchAtLoginControlling {

    public private(set) var state: LaunchAtLoginState = .disabled

    public init() {
        refresh()
    }

    private var isBundled: Bool {
        Bundle.main.bundleIdentifier?.isEmpty == false && Bundle.main.bundleURL.pathExtension == "app"
    }

    public func refresh() {
        guard isBundled else {
            state = .unavailable(reason: "Launch at login needs the bundled app. Build with scripts/make-app.sh.")
            return
        }

        switch SMAppService.mainApp.status {
        case .enabled: state = .enabled
        case .requiresApproval: state = .requiresApproval
        case .notRegistered, .notFound: state = .disabled
        @unknown default: state = .disabled
        }
    }

    public func setEnabled(_ enabled: Bool) throws {
        guard isBundled else { return }
        defer { refresh() }

        if enabled {
            guard SMAppService.mainApp.status != .enabled else { return }
            try SMAppService.mainApp.register()
        } else {
            guard SMAppService.mainApp.status != .notRegistered else { return }
            try SMAppService.mainApp.unregister()
        }
    }

    /// Opens Login Items, for the `requiresApproval` case.
    public static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
