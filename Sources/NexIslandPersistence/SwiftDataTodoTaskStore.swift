import Foundation
import NexIslandCore
import SwiftData

/// SwiftData implementation of `TodoTaskStoring`.
@MainActor
public final class SwiftDataTodoTaskStore: TodoTaskStoring {

    private let context: ModelContext

    public init(stack: IslandDataStack) {
        self.context = stack.context
    }

    public func loadTasks() throws -> [TodoTask] {
        let descriptor = FetchDescriptor<TodoTaskRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return try context.fetch(descriptor).map(\.domainValue)
    }

    public func save(_ task: TodoTask) throws {
        if let existing = try record(for: task.id) {
            existing.apply(task)
        } else {
            context.insert(TodoTaskRecord(task))
        }
        try context.save()
    }

    public func delete(id: UUID) throws {
        guard let existing = try record(for: id) else { return }
        context.delete(existing)
        try context.save()
    }

    @discardableResult
    public func deleteCompleted() throws -> Int {
        let descriptor = FetchDescriptor<TodoTaskRecord>(
            predicate: #Predicate { $0.isCompleted }
        )
        let completed = try context.fetch(descriptor)
        for record in completed {
            context.delete(record)
        }
        try context.save()
        return completed.count
    }

    private func record(for id: UUID) throws -> TodoTaskRecord? {
        var descriptor = FetchDescriptor<TodoTaskRecord>(
            predicate: #Predicate { $0.id == id }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
