import NexIslandCore
import NexIslandShell
import SwiftUI

/// Calendar, as an island module.
@MainActor
public final class CalendarModule: IslandModule {

    public let id = "calendar"
    public let title = "Calendar"
    public let systemImage = "calendar"

    /// Below a running Pomodoro and the task count: useful, rarely urgent.
    public let compactAccessoryPriority = 3

    private let viewModel: CalendarViewModel

    public init(
        provider: any CalendarEventProviding,
        notifications: any IslandNotificationScheduling,
        calendar: Calendar = .current
    ) {
        self.viewModel = CalendarViewModel(
            provider: provider,
            notifications: notifications,
            calendar: calendar
        )
    }

    public func compactAccessory() -> AnyView? {
        // Only worth the space when there is something to count down to, and
        // only once it is close enough to matter.
        guard
            viewModel.access.canRead,
            let next = viewModel.nextEvent,
            let seconds = viewModel.timeUntilNextEvent(at: Date()),
            seconds < 3 * 60 * 60
        else { return nil }

        return AnyView(CalendarCompactAccessory(viewModel: viewModel, event: next))
    }

    public func expandedContent() -> AnyView {
        AnyView(CalendarWidgetView(viewModel: viewModel))
    }

    public func refresh() {
        viewModel.refresh()
    }

    /// How long before the next event its reminder fires.
    public func setReminderLeadMinutes(_ minutes: Int) {
        guard viewModel.reminderLeadMinutes != minutes else { return }
        viewModel.reminderLeadMinutes = max(1, minutes)
        viewModel.refresh()
    }
}
