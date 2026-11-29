import Foundation

/// Persistence port for tasks.
///
/// Declared here, in the domain, and implemented in `NexIslandPersistence`. The
/// Todo feature therefore depends on this protocol and not on SwiftData, which
/// is what lets it be driven by an in-memory double in tests.
@MainActor
public protocol TodoTaskStoring: AnyObject {
    func loadTasks() throws -> [TodoTask]

    /// Inserts or updates by `id`.
    func save(_ task: TodoTask) throws

    func delete(id: UUID) throws

    /// Removes every completed task. Returns how many were removed.
    @discardableResult
    func deleteCompleted() throws -> Int
}
