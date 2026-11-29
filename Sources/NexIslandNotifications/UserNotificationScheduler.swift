import Foundation
import NexIslandCore
import UserNotifications

/// `UserNotifications` implementation of `IslandNotificationScheduling`.
///
/// ## Why the availability guard exists
/// `UNUserNotificationCenter.current()` traps when the process has no bundle
/// identifier, which is exactly the case for the binary `swift run` produces.
/// Rather than make day-to-day development crash on the first finished
/// Pomodoro, the scheduler reports itself unavailable and the UI says so.
/// Everything works normally in the bundle from `scripts/make-app.sh`.
@MainActor
public final class UserNotificationScheduler: NSObject, IslandNotificationScheduling {

    public let isAvailable: Bool
    public private(set) var authorization: NotificationAuthorization

    public override init() {
        if let identifier = Bundle.main.bundleIdentifier, !identifier.isEmpty {
            isAvailable = true
            authorization = .notDetermined
        } else {
            isAvailable = false
            authorization = .unavailable(
                reason: "Notifications need a bundled app. Build with scripts/make-app.sh."
            )
        }

        super.init()

        if isAvailable {
            UNUserNotificationCenter.current().delegate = self
        } else {
            IslandLog.app.notice("Notifications unavailable: process has no bundle identifier")
        }
    }

    // MARK: Authorization

    public func refreshAuthorization() async {
        guard isAvailable else { return }
        // Only the status crosses back, not the settings object: before the
        // macOS 26 SDK `UNNotificationSettings` is not `Sendable`, and Swift 6
        // refuses to return it from the system's executor.
        let status: UNAuthorizationStatus = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
        authorization = Self.map(status)
    }

    @discardableResult
    public func requestAuthorization() async -> NotificationAuthorization {
        guard isAvailable else { return authorization }

        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            authorization = granted ? .authorized : .denied
        } catch {
            IslandLog.app.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
            authorization = .denied
        }

        return authorization
    }

    // MARK: Scheduling

    public func schedule(_ request: IslandNotificationRequest) {
        guard isAvailable else { return }

        // An alert for a moment that has already passed is noise, not a
        // reminder.
        let delay = request.fireDate.timeIntervalSinceNow
        guard delay > 0.5 else { return }

        // Replace rather than stack: re-arming the same timer must not leave
        // the previous alert pending.
        cancel(id: request.id)

        Task { @MainActor [weak self] in
            guard let self else { return }

            // Ask the first time an alert is actually needed, rather than at
            // launch: a permission prompt the moment an app opens, before it
            // has done anything, is the fastest way to get itself denied.
            if self.authorization == .notDetermined {
                await self.requestAuthorization()
            }
            guard self.authorization.isAuthorized else { return }

            let content = UNMutableNotificationContent()
            content.title = request.title
            content.body = request.body
            if request.playsSound { content.sound = .default }

            let notification = UNNotificationRequest(
                identifier: request.id,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(
                    timeInterval: max(1, request.fireDate.timeIntervalSinceNow),
                    repeats: false
                )
            )

            do {
                try await UNUserNotificationCenter.current().add(notification)
            } catch {
                IslandLog.app.error("Could not schedule \(request.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    public func cancel(id: String) {
        guard isAvailable else { return }
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [id])
    }

    // MARK: Helpers

    private static func map(_ status: UNAuthorizationStatus) -> NotificationAuthorization {
        switch status {
        case .notDetermined: .notDetermined
        case .authorized, .provisional, .ephemeral: .authorized
        case .denied: .denied
        @unknown default: .denied
        }
    }
}

extension UserNotificationScheduler: UNUserNotificationCenterDelegate {

    /// NexIsland runs as an accessory app, so without this the system would
    /// suppress alerts whenever the app counted as frontmost.
    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
