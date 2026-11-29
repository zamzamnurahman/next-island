import NexIslandCore
import NexIslandShell
import SwiftUI

/// Pomodoro, as an island module.
@MainActor
public final class PomodoroModule: IslandModule {

    public let id = "pomodoro"
    public let title = "Focus"
    public let systemImage = "timer"

    /// Highest of the three: a running countdown is the one thing that has to
    /// be visible without opening the dashboard.
    public let compactAccessoryPriority = 10

    private let viewModel: PomodoroViewModel

    public init(
        sessionStore: any PomodoroSessionStoring,
        preferences: any PreferencesStoring,
        notifications: any IslandNotificationScheduling
    ) {
        self.viewModel = PomodoroViewModel(
            sessionStore: sessionStore,
            preferences: preferences,
            notifications: notifications
        )
    }

    public func compactAccessory() -> AnyView? {
        // Only while there is a clock to watch. An idle timer says nothing, and
        // the space beside the notch is scarce.
        guard !viewModel.isIdle else { return nil }
        return AnyView(PomodoroCompactAccessory(viewModel: viewModel))
    }

    public func expandedContent() -> AnyView {
        AnyView(PomodoroWidgetView(viewModel: viewModel))
    }

    /// Re-checks the wall clock — called when the island is opened, in case a
    /// phase ended during a long system sleep.
    public func refresh() {
        viewModel.refresh()
    }
}
