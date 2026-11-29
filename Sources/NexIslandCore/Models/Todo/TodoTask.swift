import Foundation

/// How urgent a task is.
public enum TaskPriority: Int, CaseIterable, Codable, Sendable, Comparable {
    case low = 0
    case medium = 1
    case high = 2

    public static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var title: String {
        switch self {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    public var systemImage: String {
        switch self {
        case .low: "arrow.down"
        case .medium: "minus"
        case .high: "arrow.up"
        }
    }
}

/// A single task.
///
/// A `Sendable` value type, not a persistence object: views and view models
/// never touch SwiftData. `NexIslandPersistence` maps between this and its own
/// stored record at the boundary, which is what lets every rule below be unit
/// tested with no store at all.
public struct TodoTask: Identifiable, Equatable, Hashable, Codable, Sendable {

    public let id: UUID
    public var title: String
    public var details: String
    public var priority: TaskPriority
    public var isCompleted: Bool
    public var createdAt: Date
    public var dueDate: Date?
    public var category: String?
    public var completedAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        details: String = "",
        priority: TaskPriority = .medium,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        dueDate: Date? = nil,
        category: String? = nil,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.priority = priority
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.dueDate = dueDate
        self.category = category
        self.completedAt = completedAt
    }

    // MARK: Derived

    public var hasDetails: Bool { !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public func isDue(onDayOf date: Date, calendar: Calendar = .current) -> Bool {
        guard let dueDate else { return false }
        return calendar.isDate(dueDate, inSameDayAs: date)
    }

    /// Past its due date and still open.
    public func isOverdue(at now: Date = Date()) -> Bool {
        guard let dueDate, !isCompleted else { return false }
        return dueDate < now
    }

    /// Returns a copy with completion toggled, stamping or clearing `completedAt`.
    public func togglingCompletion(at now: Date = Date()) -> TodoTask {
        var copy = self
        copy.isCompleted.toggle()
        copy.completedAt = copy.isCompleted ? now : nil
        return copy
    }
}
