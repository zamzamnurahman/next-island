import Foundation
import NexIslandCore
import SwiftData

/// Owns the SwiftData container.
///
/// Local-first, as the plan requires: a single store file under Application
/// Support, no account, no backend, no network.
@MainActor
public final class IslandDataStack {

    public let container: ModelContainer

    public var context: ModelContext { container.mainContext }

    /// - Parameters:
    ///   - storeURL: Where to keep the store. Defaults to Application Support.
    ///   - inMemory: Used by tests, so they never touch the user's data.
    public init(storeURL: URL? = nil, inMemory: Bool = false) throws {
        // Adding an entity is a lightweight migration SwiftData performs on
        // open, so Phase 5's notes join an existing Phase 2 store untouched.
        let schema = Schema([
            TodoTaskRecord.self,
            PomodoroSessionRecord.self,
            NoteRecord.self
        ])

        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else {
            let url = try storeURL ?? Self.defaultStoreURL()
            configuration = ModelConfiguration(schema: schema, url: url)
            IslandLog.app.info("Opening store at \(url.path, privacy: .public)")
        }

        container = try ModelContainer(for: schema, configurations: configuration)
    }

    /// `~/Library/Application Support/NexIsland/NexIsland.store`
    public static func defaultStoreURL() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = support.appendingPathComponent("NexIsland", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("NexIsland.store")
    }
}
