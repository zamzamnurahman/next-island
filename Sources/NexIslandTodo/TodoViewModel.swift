import Foundation
import NexIslandCore
import Observation

/// Presentation state for the Tasks module.
///
/// Holds no querying rules of its own: filtering, ordering and progress all
/// come from `TodoQuery` in the domain, which is where they can be tested. This
/// type is the part that talks to the store and holds the draft the user is
/// typing.
@MainActor
@Observable
public final class TodoViewModel {

    // MARK: State

    public private(set) var tasks: [TodoTask] = []
    public private(set) var filter: TodoFilter
    public private(set) var errorMessage: String?

    /// Quick-add draft.
    public var draftTitle: String = ""
    public var draftPriority: TaskPriority = .medium
    public var draftDueDate: Date?

    /// Which task has its inline editor open.
    public var editingTaskID: UUID?

    // MARK: Dependencies

    private let store: any TodoTaskStoring
    private let preferences: any PreferencesStoring
    private let calendar: Calendar
    private let clock: () -> Date

    public init(
        store: any TodoTaskStoring,
        preferences: any PreferencesStoring,
        calendar: Calendar = .current,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.store = store
        self.preferences = preferences
        self.calendar = calendar
        self.clock = clock
        self.filter = preferences.todoFilter
        reload()
    }

    // MARK: Derived

    public var visibleTasks: [TodoTask] {
        TodoQuery.tasks(tasks, matching: filter, on: clock(), calendar: calendar)
    }

    public var todayProgress: TodoProgress {
        TodoQuery.todayProgress(tasks, on: clock(), calendar: calendar)
    }

    public var overdueCount: Int {
        let now = clock()
        return tasks.filter { $0.isOverdue(at: now) }.count
    }

    public var categories: [String] { TodoQuery.categories(in: tasks) }

    public var hasCompletedTasks: Bool { tasks.contains(where: \.isCompleted) }

    public func count(for filter: TodoFilter) -> Int {
        TodoQuery.tasks(tasks, matching: filter, on: clock(), calendar: calendar).count
    }

    // MARK: Intent

    public func setFilter(_ newFilter: TodoFilter) {
        guard filter != newFilter else { return }
        filter = newFilter
        preferences.todoFilter = newFilter
        editingTaskID = nil
    }

    public func reload() {
        do {
            tasks = try store.loadTasks()
            errorMessage = nil
        } catch {
            report(error, context: "Could not load tasks")
        }
    }

    /// Creates a task from the quick-add draft.
    ///
    /// The due date is deliberately kept afterwards: adding three tasks for
    /// tomorrow should not mean setting tomorrow three times.
    public func addDraftTask() {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        let task = TodoTask(
            title: title,
            priority: draftPriority,
            createdAt: clock(),
            dueDate: draftDueDate
        )

        guard persist(task) else { return }
        draftTitle = ""
    }

    public func toggleCompletion(of task: TodoTask) {
        persist(task.togglingCompletion(at: clock()))
    }

    public func update(_ task: TodoTask) {
        persist(task)
    }

    public func delete(_ task: TodoTask) {
        do {
            try store.delete(id: task.id)
            if editingTaskID == task.id { editingTaskID = nil }
            reload()
        } catch {
            report(error, context: "Could not delete the task")
        }
    }

    public func clearCompleted() {
        do {
            try store.deleteCompleted()
            reload()
        } catch {
            report(error, context: "Could not clear completed tasks")
        }
    }

    public func dismissError() {
        errorMessage = nil
    }

    // MARK: Helpers

    @discardableResult
    private func persist(_ task: TodoTask) -> Bool {
        do {
            try store.save(task)
            reload()
            return true
        } catch {
            report(error, context: "Could not save the task")
            return false
        }
    }

    private func report(_ error: Error, context: String) {
        IslandLog.shell.error("\(context, privacy: .public): \(error.localizedDescription, privacy: .public)")
        errorMessage = context
    }

    // MARK: Date helpers for the UI

    /// Quick due-date offers, resolved against the injected clock.
    public enum DueDateOffer: String, CaseIterable, Sendable {
        case none
        case today
        case tomorrow
        case inThreeDays
        case nextWeek

        public var title: String {
            switch self {
            case .none: "No due date"
            case .today: "Today"
            case .tomorrow: "Tomorrow"
            case .inThreeDays: "In 3 days"
            case .nextWeek: "Next week"
            }
        }
    }

    public func date(for offer: DueDateOffer) -> Date? {
        let now = clock()
        let startOfToday = calendar.startOfDay(for: now)

        // Due dates land at the end of the working day rather than at midnight,
        // so a task due "today" is not instantly overdue.
        func endOfDay(_ day: Date) -> Date? {
            calendar.date(byAdding: DateComponents(hour: 18), to: day)
        }

        switch offer {
        case .none: return nil
        case .today: return endOfDay(startOfToday)
        case .tomorrow:
            guard let day = calendar.date(byAdding: .day, value: 1, to: startOfToday) else { return nil }
            return endOfDay(day)
        case .inThreeDays:
            guard let day = calendar.date(byAdding: .day, value: 3, to: startOfToday) else { return nil }
            return endOfDay(day)
        case .nextWeek:
            guard let day = calendar.date(byAdding: .day, value: 7, to: startOfToday) else { return nil }
            return endOfDay(day)
        }
    }

    /// Short label for a due date, relative to now where that reads better.
    public func dueDateLabel(for date: Date) -> String {
        let now = clock()
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate(
            calendar.isDate(date, equalTo: now, toGranularity: .year) ? "d MMM" : "d MMM yyyy"
        )
        return formatter.string(from: date)
    }
}
