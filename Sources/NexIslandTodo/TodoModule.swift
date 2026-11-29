import NexIslandCore
import NexIslandShell
import SwiftUI

/// Tasks, as an island module.
///
/// The whole feature is reachable from here and nowhere else: the app builds one
/// of these with a store and registers it. Nothing in the shell, the window
/// layer or any other module refers to a task.
@MainActor
public final class TodoModule: IslandModule {

    public let id = "tasks"
    public let title = "Tasks"
    public let systemImage = "checklist"

    /// Below the Pomodoro countdown but above calendar information: a task
    /// count is useful at a glance, a running timer is urgent.
    public let compactAccessoryPriority = 5

    private let viewModel: TodoViewModel

    public init(
        store: any TodoTaskStoring,
        preferences: any PreferencesStoring,
        calendar: Calendar = .current
    ) {
        self.viewModel = TodoViewModel(
            store: store,
            preferences: preferences,
            calendar: calendar
        )
    }

    public func compactAccessory() -> AnyView? {
        // Nothing due and nothing done today: stay quiet rather than show a
        // zero. The compact bar has very little room, and "0" is not news.
        guard viewModel.todayProgress.total > 0 else { return nil }
        return AnyView(TodoCompactAccessory(viewModel: viewModel))
    }

    public func expandedContent() -> AnyView {
        AnyView(TodoWidgetView(viewModel: viewModel))
    }

    /// Re-reads the store, for when something outside the module changed it.
    public func reload() {
        viewModel.reload()
    }
}
