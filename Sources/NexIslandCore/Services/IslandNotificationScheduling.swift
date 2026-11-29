import Foundation

/// One user-facing alert.
public struct IslandNotificationRequest: Identifiable, Equatable, Sendable {

    public let id: String
    public var title: String
    public var body: String
    public var fireDate: Date
    public var playsSound: Bool

    public init(
        id: String,
        title: String,
        body: String,
        fireDate: Date,
        playsSound: Bool = true
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.fireDate = fireDate
        self.playsSound = playsSound
    }
}

/// Whether alerts can be shown.
public enum NotificationAuthorization: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    /// UserNotifications cannot be used in this process — see `isAvailable`.
    case unavailable(reason: String)

    public var isAuthorized: Bool { self == .authorized }
}

/// Notification port.
@MainActor
public protocol IslandNotificationScheduling: AnyObject {

    /// `false` when the process cannot use notifications at all — notably an
    /// unbundled binary, which has no bundle identifier for the notification
    /// centre to attribute alerts to.
    var isAvailable: Bool { get }

    var authorization: NotificationAuthorization { get }

    func refreshAuthorization() async

    @discardableResult
    func requestAuthorization() async -> NotificationAuthorization

    /// Arms an alert, replacing any existing one with the same id, and returns
    /// at once. A fire date in the past is dropped.
    ///
    /// Deliberately not `async`: a feature arming a timer should not have to
    /// start a `Task` and then be unable to say when it finished. The adapter
    /// owns whatever asynchronous work the system needs, and delivery is
    /// best-effort either way — an alert is not something to block a UI on.
    func schedule(_ request: IslandNotificationRequest)

    func cancel(id: String)
}
