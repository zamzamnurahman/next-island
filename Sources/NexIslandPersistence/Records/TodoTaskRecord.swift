import Foundation
import NexIslandCore
import SwiftData

/// SwiftData's stored form of a task.
///
/// Separate from the domain's `TodoTask` on purpose. The store is free to gain
/// indexes, migrations and schema versions without any of that reaching the
/// views, and the domain stays a `Sendable` value type.
@Model
public final class TodoTaskRecord {

    @Attribute(.unique) public var id: UUID
    public var title: String
    public var details: String
    /// `TaskPriority.rawValue`. Stored as an integer so a future priority level
    /// does not need a schema migration.
    public var priorityRaw: Int
    public var isCompleted: Bool
    public var createdAt: Date
    public var dueDate: Date?
    public var category: String?
    public var completedAt: Date?

    public init(
        id: UUID,
        title: String,
        details: String,
        priorityRaw: Int,
        isCompleted: Bool,
        createdAt: Date,
        dueDate: Date?,
        category: String?,
        completedAt: Date?
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.priorityRaw = priorityRaw
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.dueDate = dueDate
        self.category = category
        self.completedAt = completedAt
    }

    public convenience init(_ task: TodoTask) {
        self.init(
            id: task.id,
            title: task.title,
            details: task.details,
            priorityRaw: task.priority.rawValue,
            isCompleted: task.isCompleted,
            createdAt: task.createdAt,
            dueDate: task.dueDate,
            category: task.category,
            completedAt: task.completedAt
        )
    }

    /// Copies a domain value over this record in place.
    public func apply(_ task: TodoTask) {
        title = task.title
        details = task.details
        priorityRaw = task.priority.rawValue
        isCompleted = task.isCompleted
        createdAt = task.createdAt
        dueDate = task.dueDate
        category = task.category
        completedAt = task.completedAt
    }

    public var domainValue: TodoTask {
        TodoTask(
            id: id,
            title: title,
            details: details,
            // An unknown stored value degrades to `medium` rather than losing
            // the task.
            priority: TaskPriority(rawValue: priorityRaw) ?? .medium,
            isCompleted: isCompleted,
            createdAt: createdAt,
            dueDate: dueDate,
            category: category,
            completedAt: completedAt
        )
    }
}
