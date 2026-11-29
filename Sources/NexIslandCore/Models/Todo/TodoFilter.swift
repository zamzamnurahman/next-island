import Foundation

/// The task views offered in the dashboard.
public enum TodoFilter: String, CaseIterable, Codable, Sendable {
    case today
    case upcoming
    case all
    case completed

    public var title: String {
        switch self {
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .all: "All"
        case .completed: "Done"
        }
    }
}

/// Completion counts for a set of tasks.
public struct TodoProgress: Equatable, Sendable {
    public let completed: Int
    public let total: Int

    public init(completed: Int, total: Int) {
        self.completed = completed
        self.total = total
    }

    public var open: Int { max(total - completed, 0) }

    /// `0...1`. An empty list counts as complete, so an empty ring reads as done
    /// rather than as zero progress.
    public var fraction: Double {
        guard total > 0 else { return 1 }
        return Double(completed) / Double(total)
    }
}

/// Pure task querying.
///
/// Filtering and ordering live here rather than in the view model so the rules
/// — what counts as "today", where overdue work shows up, how ties break — are
/// testable and stated once.
public enum TodoQuery {

    /// Applies a filter.
    ///
    /// `today` deliberately includes overdue open tasks: work that slipped is
    /// still today's problem, and a task that silently disappears from Today
    /// the moment it is late is the main way a todo list loses trust.
    public static func tasks(
        _ tasks: [TodoTask],
        matching filter: TodoFilter,
        on referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [TodoTask] {
        let matched: [TodoTask]

        switch filter {
        case .today:
            matched = tasks.filter { task in
                guard !task.isCompleted else { return false }
                if task.isDue(onDayOf: referenceDate, calendar: calendar) { return true }
                return task.isOverdue(at: referenceDate)
            }

        case .upcoming:
            matched = tasks.filter { task in
                guard !task.isCompleted, let dueDate = task.dueDate else { return false }
                return dueDate > referenceDate
                    && !calendar.isDate(dueDate, inSameDayAs: referenceDate)
            }

        case .all:
            matched = tasks.filter { !$0.isCompleted }

        case .completed:
            matched = tasks.filter(\.isCompleted)
        }

        return sorted(matched, for: filter)
    }

    /// Ordering per filter: open work by urgency, finished work by recency.
    public static func sorted(_ tasks: [TodoTask], for filter: TodoFilter) -> [TodoTask] {
        switch filter {
        case .completed:
            return tasks.sorted { lhs, rhs in
                let left = lhs.completedAt ?? lhs.createdAt
                let right = rhs.completedAt ?? rhs.createdAt
                if left != right { return left > right }
                return lhs.createdAt > rhs.createdAt
            }

        case .today, .upcoming, .all:
            return tasks.sorted { lhs, rhs in
                // Dated work first, earliest due date first, then higher
                // priority, then oldest — a stable order a user can predict.
                switch (lhs.dueDate, rhs.dueDate) {
                case let (left?, right?) where left != right:
                    return left < right
                case (nil, .some):
                    return false
                case (.some, nil):
                    return true
                default:
                    break
                }
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
    }

    /// Progress across today's workload — the figure the compact bar reports.
    public static func todayProgress(
        _ tasks: [TodoTask],
        on referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> TodoProgress {
        let relevant = tasks.filter { task in
            if task.isDue(onDayOf: referenceDate, calendar: calendar) { return true }
            if task.isOverdue(at: referenceDate) { return true }
            if task.isCompleted, let completedAt = task.completedAt {
                return calendar.isDate(completedAt, inSameDayAs: referenceDate)
            }
            return false
        }

        return TodoProgress(
            completed: relevant.filter(\.isCompleted).count,
            total: relevant.count
        )
    }

    /// Distinct categories in use, alphabetically.
    public static func categories(in tasks: [TodoTask]) -> [String] {
        let names = tasks.compactMap { $0.category?.trimmingCharacters(in: .whitespaces) }
        return Set(names.filter { !$0.isEmpty }).sorted()
    }
}
