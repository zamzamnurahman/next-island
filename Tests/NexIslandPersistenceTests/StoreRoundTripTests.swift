import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandPersistence

/// Exercised against an in-memory container, so these never touch the user's
/// real store.
@MainActor
final class StoreRoundTripTests: XCTestCase {

    private var stack: IslandDataStack!

    override func setUp() async throws {
        try await super.setUp()
        stack = try IslandDataStack(inMemory: true)
    }

    override func tearDown() async throws {
        stack = nil
        try await super.tearDown()
    }

    // MARK: Tasks

    func testTaskSurvivesARoundTripIntact() throws {
        let store = SwiftDataTodoTaskStore(stack: stack)
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let task = TodoTask(
            title: "Ship Phase 2",
            details: "Todo, Calendar, Pomodoro",
            priority: .high,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            dueDate: due,
            category: "NexIsland"
        )

        try store.save(task)

        let loaded = try store.loadTasks()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first, task)
    }

    func testSavingAnExistingIDUpdatesRatherThanDuplicates() throws {
        let store = SwiftDataTodoTaskStore(stack: stack)
        let task = TodoTask(title: "Draft", priority: .low)
        try store.save(task)

        var edited = task
        edited.title = "Draft, revised"
        edited.priority = .high
        try store.save(edited)

        let loaded = try store.loadTasks()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.title, "Draft, revised")
        XCTAssertEqual(loaded.first?.priority, .high)
    }

    func testCompletionStampIsPersisted() throws {
        let store = SwiftDataTodoTaskStore(stack: stack)
        let task = TodoTask(title: "Commit Phase 1")
        try store.save(task)

        let completed = task.togglingCompletion(at: Date(timeIntervalSince1970: 1_750_000_000))
        try store.save(completed)

        let loaded = try XCTUnwrap(try store.loadTasks().first)
        XCTAssertTrue(loaded.isCompleted)
        XCTAssertEqual(loaded.completedAt, Date(timeIntervalSince1970: 1_750_000_000))
    }

    func testDeleteRemovesOnlyTheRequestedTask() throws {
        let store = SwiftDataTodoTaskStore(stack: stack)
        let keep = TodoTask(title: "Keep")
        let drop = TodoTask(title: "Drop")
        try store.save(keep)
        try store.save(drop)

        try store.delete(id: drop.id)

        let loaded = try store.loadTasks()
        XCTAssertEqual(loaded.map(\.title), ["Keep"])
    }

    func testDeleteCompletedClearsOnlyFinishedWork() throws {
        let store = SwiftDataTodoTaskStore(stack: stack)
        try store.save(TodoTask(title: "Open"))
        try store.save(TodoTask(title: "Done", isCompleted: true))
        try store.save(TodoTask(title: "Also done", isCompleted: true))

        let removed = try store.deleteCompleted()

        XCTAssertEqual(removed, 2)
        XCTAssertEqual(try store.loadTasks().map(\.title), ["Open"])
    }

    func testUnknownStoredPriorityDegradesInsteadOfLosingTheTask() throws {
        // A value this build does not know, as a future version might write.
        stack.context.insert(
            TodoTaskRecord(
                id: UUID(),
                title: "From the future",
                details: "",
                priorityRaw: 99,
                isCompleted: false,
                createdAt: Date(),
                dueDate: nil,
                category: nil,
                completedAt: nil
            )
        )
        try stack.context.save()

        let loaded = try SwiftDataTodoTaskStore(stack: stack).loadTasks()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.priority, .medium)
    }

    // MARK: Pomodoro sessions

    func testSessionsAreScopedToTheirDay() throws {
        let store = SwiftDataPomodoroSessionStore(stack: stack)
        let today = Date(timeIntervalSince1970: 1_764_460_000)
        let yesterday = today.addingTimeInterval(-24 * 60 * 60)

        try store.record(session(endedAt: today))
        try store.record(session(endedAt: today.addingTimeInterval(60)))
        try store.record(session(endedAt: yesterday))

        XCTAssertEqual(try store.sessions(onDayOf: today).count, 2)
        XCTAssertEqual(try store.sessions(onDayOf: yesterday).count, 1)
    }

    func testSessionsInRangeComeBackOldestFirst() throws {
        let store = SwiftDataPomodoroSessionStore(stack: stack)
        let base = Date(timeIntervalSince1970: 1_764_460_000)

        try store.record(session(endedAt: base.addingTimeInterval(300)))
        try store.record(session(endedAt: base))
        try store.record(session(endedAt: base.addingTimeInterval(150)))

        let loaded = try store.sessions(from: base.addingTimeInterval(-1), to: base.addingTimeInterval(1000))
        XCTAssertEqual(loaded.map(\.endedAt), [
            base,
            base.addingTimeInterval(150),
            base.addingTimeInterval(300)
        ])
    }

    func testDailyStatsCountOnlyCompletedFocusIntervals() throws {
        let store = SwiftDataPomodoroSessionStore(stack: stack)
        let day = Date(timeIntervalSince1970: 1_764_460_000)

        try store.record(session(endedAt: day, duration: 1500, ranToCompletion: true))
        try store.record(session(endedAt: day, duration: 600, ranToCompletion: false))
        try store.record(
            session(endedAt: day, phase: .shortBreak, duration: 300, ranToCompletion: true)
        )

        let stats = PomodoroDailyStats.summarize(try store.sessions(onDayOf: day))

        XCTAssertEqual(stats.focusSessions, 1)
        XCTAssertEqual(stats.focusTime, 2100, accuracy: 0.001)
        XCTAssertEqual(stats.breakTime, 300, accuracy: 0.001)
    }

    func testUnknownStoredPhaseIsSkippedRatherThanCrashing() throws {
        stack.context.insert(
            PomodoroSessionRecord(
                id: UUID(),
                phaseRaw: "deepWork",
                startedAt: Date(),
                endedAt: Date(),
                plannedDuration: 60,
                ranToCompletion: true
            )
        )
        try stack.context.save()

        let loaded = try SwiftDataPomodoroSessionStore(stack: stack)
            .sessions(from: .distantPast, to: .distantFuture)
        XCTAssertTrue(loaded.isEmpty)
    }

    // MARK: Helpers

    private func session(
        endedAt: Date,
        phase: PomodoroPhase = .focus,
        duration: TimeInterval = 1500,
        ranToCompletion: Bool = true
    ) -> CompletedPomodoroSession {
        CompletedPomodoroSession(
            phase: phase,
            startedAt: endedAt.addingTimeInterval(-duration),
            endedAt: endedAt,
            plannedDuration: duration,
            ranToCompletion: ranToCompletion
        )
    }
}

@MainActor
final class NoteStoreTests: XCTestCase {

    func testNotesRoundTripAndUpdateInPlace() throws {
        let stack = try IslandDataStack(inMemory: true)
        let store = SwiftDataNoteStore(stack: stack)
        var note = Note(body: "First draft", createdAt: Date(timeIntervalSince1970: 100))
        try store.save(note)

        note.body = "Second draft"
        note.isPinned = true
        note.updatedAt = Date(timeIntervalSince1970: 200)
        try store.save(note)

        let loaded = try store.loadNotes()
        XCTAssertEqual(loaded, [note])

        try store.delete(id: note.id)
        XCTAssertTrue(try store.loadNotes().isEmpty)
    }

    func testFeatureValuesRoundTripThroughPreferences() {
        let suite = "NexIslandTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        store.setCodableValue(TemperatureUnit.fahrenheit, forKey: "weather.unit")
        XCTAssertEqual(UserDefaultsPreferencesStore(defaults: defaults).codableValue(TemperatureUnit.self, forKey: "weather.unit"), .fahrenheit)

        store.setCodableValue(Optional<TemperatureUnit>.none, forKey: "weather.unit")
        XCTAssertNil(store.codableValue(TemperatureUnit.self, forKey: "weather.unit"))
    }

    func testIslandSettingsPersist() {
        let suite = "NexIslandTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertEqual(store.islandSettings, .default)
        store.islandSettings = IslandSettings(accent: .green, hiddenModules: ["music"])
        XCTAssertEqual(UserDefaultsPreferencesStore(defaults: defaults).islandSettings.accent, .green)
    }
}
