import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandTodo

@MainActor
final class TodoModuleTests: XCTestCase {

    private var store: InMemoryTaskStore!
    private var preferences: InMemoryPreferencesStore!
    private var clock: TestClock!

    override func setUp() async throws {
        try await super.setUp()
        store = InMemoryTaskStore()
        preferences = InMemoryPreferencesStore()
        clock = TestClock(now: TestClock.date(2026, 11, 25, 12, 0))
    }

    private func makeViewModel() -> TodoViewModel {
        TodoViewModel(
            store: store,
            preferences: preferences,
            calendar: TestClock.calendar,
            clock: clock.reader
        )
    }

    // MARK: Quick add

    func testQuickAddCreatesATaskAndClearsOnlyTheTitle() {
        let viewModel = makeViewModel()
        viewModel.draftTitle = "  Write the changelog  "
        viewModel.draftPriority = .high
        viewModel.draftDueDate = TestClock.date(2026, 11, 25, 18, 0)

        viewModel.addDraftTask()

        XCTAssertEqual(viewModel.tasks.count, 1)
        XCTAssertEqual(viewModel.tasks.first?.title, "Write the changelog")
        XCTAssertEqual(viewModel.tasks.first?.priority, .high)
        XCTAssertEqual(viewModel.draftTitle, "")
        XCTAssertNotNil(
            viewModel.draftDueDate,
            "The due date is kept so several tasks for the same day are quick to add"
        )
    }

    func testBlankTitlesAreIgnored() {
        let viewModel = makeViewModel()
        viewModel.draftTitle = "   "
        viewModel.addDraftTask()
        XCTAssertTrue(viewModel.tasks.isEmpty)
    }

    // MARK: Completion

    func testTogglingCompletionPersistsAndMovesTheTaskBetweenFilters() {
        let viewModel = makeViewModel()
        viewModel.draftTitle = "Ship it"
        viewModel.draftDueDate = TestClock.date(2026, 11, 25, 18, 0)
        viewModel.addDraftTask()

        let task = viewModel.tasks[0]
        XCTAssertEqual(viewModel.count(for: .today), 1)

        viewModel.toggleCompletion(of: task)

        XCTAssertEqual(viewModel.count(for: .today), 0)
        XCTAssertEqual(viewModel.count(for: .completed), 1)
        XCTAssertEqual(viewModel.tasks.first?.completedAt, clock.now)
    }

    func testDeletingClosesTheInlineEditor() {
        let viewModel = makeViewModel()
        viewModel.draftTitle = "Temporary"
        viewModel.addDraftTask()

        let task = viewModel.tasks[0]
        viewModel.editingTaskID = task.id
        viewModel.delete(task)

        XCTAssertTrue(viewModel.tasks.isEmpty)
        XCTAssertNil(viewModel.editingTaskID)
    }

    func testClearCompletedLeavesOpenWorkAlone() {
        let viewModel = makeViewModel()
        viewModel.draftTitle = "Open"
        viewModel.addDraftTask()
        viewModel.draftTitle = "Closed"
        viewModel.addDraftTask()

        let closed = try! XCTUnwrap(viewModel.tasks.first { $0.title == "Closed" })
        viewModel.toggleCompletion(of: closed)
        viewModel.clearCompleted()

        XCTAssertEqual(viewModel.tasks.map(\.title), ["Open"])
    }

    // MARK: Filter persistence

    func testTheChosenFilterIsRememberedAcrossLaunches() {
        let viewModel = makeViewModel()
        viewModel.setFilter(.upcoming)
        XCTAssertEqual(preferences.todoFilter, .upcoming)

        let relaunched = makeViewModel()
        XCTAssertEqual(relaunched.filter, .upcoming)
    }

    func testChangingFilterClosesAnOpenEditor() {
        let viewModel = makeViewModel()
        viewModel.draftTitle = "Something"
        viewModel.addDraftTask()
        viewModel.editingTaskID = viewModel.tasks[0].id

        viewModel.setFilter(.all)
        XCTAssertNil(viewModel.editingTaskID)
    }

    // MARK: Due dates

    func testQuickDueDatesLandAtTheEndOfTheWorkingDayNotMidnight() throws {
        let viewModel = makeViewModel()
        let today = try XCTUnwrap(viewModel.date(for: .today))

        XCTAssertEqual(TestClock.calendar.component(.hour, from: today), 18)
        XCTAssertFalse(
            TodoTask(title: "x", dueDate: today).isOverdue(at: clock.now),
            "A task due today must not be born overdue"
        )
    }

    func testQuickDueDateOffsetsAreCorrect() throws {
        let viewModel = makeViewModel()

        XCTAssertNil(viewModel.date(for: .none))
        let tomorrow = try XCTUnwrap(viewModel.date(for: .tomorrow))
        XCTAssertEqual(TestClock.calendar.component(.day, from: tomorrow), 26)

        let nextWeek = try XCTUnwrap(viewModel.date(for: .nextWeek))
        XCTAssertEqual(TestClock.calendar.component(.day, from: nextWeek), 2)
        XCTAssertEqual(TestClock.calendar.component(.month, from: nextWeek), 12)
    }

    func testDueDateLabelsUseRelativeWordsWhereTheyReadBetter() throws {
        let viewModel = makeViewModel()
        XCTAssertEqual(viewModel.dueDateLabel(for: TestClock.date(2026, 11, 25, 9, 0)), "Today")
        XCTAssertEqual(viewModel.dueDateLabel(for: TestClock.date(2026, 11, 26, 9, 0)), "Tomorrow")
        XCTAssertEqual(viewModel.dueDateLabel(for: TestClock.date(2026, 11, 24, 9, 0)), "Yesterday")
    }

    // MARK: Overdue reporting

    func testOverdueWorkIsCountedAndSurfacedInToday() {
        let overdue = TodoTask(
            title: "Late",
            createdAt: TestClock.date(2026, 11, 1),
            dueDate: TestClock.date(2026, 11, 20, 9, 0)
        )
        store = InMemoryTaskStore(tasks: [overdue])

        let viewModel = makeViewModel()
        XCTAssertEqual(viewModel.overdueCount, 1)
        XCTAssertEqual(viewModel.visibleTasks.map(\.title), ["Late"])
    }

    // MARK: Failures

    func testAStoreFailureIsReportedRatherThanSwallowed() {
        store.failureToThrow = CocoaError(.fileNoSuchFile)
        let viewModel = makeViewModel()

        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertTrue(viewModel.tasks.isEmpty)

        viewModel.dismissError()
        XCTAssertNil(viewModel.errorMessage)
    }

    // MARK: Module surface

    func testTheCompactAccessoryStaysQuietWhenThereIsNothingToSay() {
        let module = TodoModule(
            store: store,
            preferences: preferences,
            calendar: TestClock.calendar
        )
        XCTAssertNil(module.compactAccessory(), "A zero is not news in a strip that narrow")
    }

    func testTheCompactAccessoryAppearsOnceThereIsWorkToday() {
        store = InMemoryTaskStore(tasks: [
            TodoTask(title: "Today", dueDate: Date())
        ])
        let module = TodoModule(store: store, preferences: preferences)
        XCTAssertNotNil(module.compactAccessory())
    }

    func testTheModuleIdentifiesItselfForTheDashboard() {
        let module = TodoModule(store: store, preferences: preferences)
        XCTAssertEqual(module.id, "tasks")
        XCTAssertEqual(module.title, "Tasks")
        XCTAssertFalse(module.systemImage.isEmpty)
    }
}
