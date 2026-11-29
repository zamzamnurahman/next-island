import NexIslandCore
import NexIslandShell
import SwiftUI

@MainActor
public final class InsightsModule: IslandModule {
    public let id = "today"
    public let title = "Today"
    public let systemImage = "sun.max"

    let viewModel: InsightsViewModel

    public init(
        tasks: any TodoTaskStoring,
        sessions: any PomodoroSessionStoring,
        calendarProvider: any CalendarEventProviding
    ) {
        viewModel = InsightsViewModel(tasks: tasks, sessions: sessions, calendarProvider: calendarProvider)
    }

    public func expandedContent() -> AnyView {
        AnyView(InsightsView(viewModel: viewModel))
    }

    public func refresh() { viewModel.refresh() }
}
