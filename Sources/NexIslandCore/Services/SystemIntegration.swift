import Foundation

public enum LaunchAtLoginState: Equatable, Sendable {
    case enabled
    case disabled
    /// Registered, but the user must approve it in System Settings.
    case requiresApproval
    case unavailable(reason: String)

    public var isOn: Bool { self == .enabled || self == .requiresApproval }
}

/// Launch-at-login port.
@MainActor
public protocol LaunchAtLoginControlling: AnyObject {
    var state: LaunchAtLoginState { get }
    func refresh()
    func setEnabled(_ enabled: Bool) throws
}

/// Global shortcut port.
@MainActor
public protocol GlobalHotKeyRegistering: AnyObject {
    /// Replaces any current registration. `.off` just unregisters. Returns
    /// `false` when the system refused the combination — usually because
    /// another app already owns it.
    @discardableResult
    func register(_ preset: HotKeyPreset, handler: @escaping @MainActor () -> Void) -> Bool
    func unregister()
}

/// Decorates a scheduler with a permission check, so turning a category of
/// alert off needs no change in the feature that raises it.
@MainActor
public final class GatedNotificationScheduler: IslandNotificationScheduling {

    private let base: any IslandNotificationScheduling
    public var isAllowed: (String) -> Bool

    public init(base: any IslandNotificationScheduling, isAllowed: @escaping (String) -> Bool) {
        self.base = base
        self.isAllowed = isAllowed
    }

    public var isAvailable: Bool { base.isAvailable }
    public var authorization: NotificationAuthorization { base.authorization }

    public func refreshAuthorization() async { await base.refreshAuthorization() }

    @discardableResult
    public func requestAuthorization() async -> NotificationAuthorization {
        await base.requestAuthorization()
    }

    public func schedule(_ request: IslandNotificationRequest) {
        guard isAllowed(request.id) else {
            // A disallowed alert must not linger from before the switch was
            // turned off.
            base.cancel(id: request.id)
            return
        }
        base.schedule(request)
    }

    public func cancel(id: String) { base.cancel(id: id) }
}
