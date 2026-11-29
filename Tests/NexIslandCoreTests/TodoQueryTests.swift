import Foundation
import XCTest
@testable import NexIslandCore

final class TodoQueryTests: XCTestCase {

    private let calendar = TestCalendar.utc
    /// Midday on a Wednesday.
    private let now = TestCalendar.date(2026, 11, 25, 12, 0)

    // MARK: Today

    func testTodayShowsWorkDueTodayAndWorkThatHasSlipped() {
        let dueToday = TodoTask(title: "Due today", dueDate: TestCalendar.date(2026, 11, 25, 18, 0))
        let overdue = TodoTask(title: "Overdue", dueDate: TestCalendar.date(2026, 11, 20, 9, 0))
        let later = TodoTask(title: "Next week", dueDate: TestCalendar.date(2026, 12, 2, 9, 0))
        let undated = TodoTask(title: "Someday")

        let today = TodoQuery.tasks(
            [dueToday, overdue, later, undated],
            matching: .today,
            on: now,
            calendar: calendar
        )

        XCTAssertEqual(today.map(\.title), ["Overdue", "Due today"])
    }

    func testTodayExcludesCompletedWork() {
        let done = TodoTask(
            title: "Done",
            isCompleted: true,
            dueDate: TestCalendar.date(2026, 11, 25, 9, 0),
            completedAt: now
        )

        XCTAssertTrue(
            TodoQuery.tasks([done], matching: .today, on: now, calendar: calendar).isEmpty
        )
    }

    // MARK: Upcoming

    func testUpcomingIsStrictlyBeyondToday() {
        let laterToday = TodoTask(title: "Later today", dueDate: TestCalendar.date(2026, 11, 25, 23, 0))
        let tomorrow = TodoTask(title: "Tomorrow", dueDate: TestCalendar.date(2026, 11, 26, 9, 0))
        let overdue = TodoTask(title: "Overdue", dueDate: TestCalendar.date(2026, 11, 1, 9, 0))

        let upcoming = TodoQuery.tasks(
            [laterToday, tomorrow, overdue],
            matching: .upcoming,
            on: now,
            calendar: calendar
        )

        XCTAssertEqual(upcoming.map(\.title), ["Tomorrow"])
    }

    func testUpcomingIgnoresUndatedWork() {
        let undated = TodoTask(title: "Someday")
        XCTAssertTrue(
            TodoQuery.tasks([undated], matching: .upcoming, on: now, calendar: calendar).isEmpty
        )
    }

    // MARK: All and Completed

    func testAllShowsEveryOpenTaskIncludingUndated() {
        let tasks = [
            TodoTask(title: "Open, undated"),
            TodoTask(title: "Open, dated", dueDate: TestCalendar.date(2026, 12, 1, 9, 0)),
            TodoTask(title: "Closed", isCompleted: true)
        ]

        let all = TodoQuery.tasks(tasks, matching: .all, on: now, calendar: calendar)
        XCTAssertEqual(Set(all.map(\.title)), ["Open, undated", "Open, dated"])
    }

    func testCompletedIsMostRecentlyFinishedFirst() {
        let first = TodoTask(
            title: "Finished first",
            isCompleted: true,
            completedAt: TestCalendar.date(2026, 11, 25, 9, 0)
        )
        let second = TodoTask(
            title: "Finished second",
            isCompleted: true,
            completedAt: TestCalendar.date(2026, 11, 25, 11, 0)
        )

        let completed = TodoQuery.tasks([first, second], matching: .completed, on: now, calendar: calendar)
        XCTAssertEqual(completed.map(\.title), ["Finished second", "Finished first"])
    }

    // MARK: Ordering

    func testDatedWorkSortsAheadOfUndatedWork() {
        let undated = TodoTask(title: "Undated", priority: .high)
        let dated = TodoTask(title: "Dated", priority: .low, dueDate: TestCalendar.date(2026, 12, 9, 9, 0))

        let sorted = TodoQuery.sorted([undated, dated], for: .all)
        XCTAssertEqual(sorted.map(\.title), ["Dated", "Undated"])
    }

    func testPriorityBreaksTiesBetweenUndatedWork() {
        let created = TestCalendar.date(2026, 11, 20, 9, 0)
        let low = TodoTask(title: "Low", priority: .low, createdAt: created)
        let high = TodoTask(title: "High", priority: .high, createdAt: created)
        let medium = TodoTask(title: "Medium", priority: .medium, createdAt: created)

        let sorted = TodoQuery.sorted([low, high, medium], for: .all)
        XCTAssertEqual(sorted.map(\.title), ["High", "Medium", "Low"])
    }

    func testOrderingIsStableForOtherwiseIdenticalTasks() {
        let created = TestCalendar.date(2026, 11, 20, 9, 0)
        let tasks = (0..<5).map { TodoTask(title: "Task \($0)", createdAt: created) }

        let first = TodoQuery.sorted(tasks, for: .all)
        let second = TodoQuery.sorted(tasks.reversed(), for: .all)
        XCTAssertEqual(first.map(\.id), second.map(\.id))
    }

    // MARK: Progress

    func testTodayProgressCountsTodaysWorkloadIncludingWhatIsAlreadyDone() {
        let tasks = [
            TodoTask(title: "Open today", dueDate: TestCalendar.date(2026, 11, 25, 17, 0)),
            TodoTask(
                title: "Done today",
                isCompleted: true,
                dueDate: TestCalendar.date(2026, 11, 25, 10, 0),
                completedAt: TestCalendar.date(2026, 11, 25, 10, 30)
            ),
            TodoTask(title: "Next month", dueDate: TestCalendar.date(2026, 12, 25, 9, 0))
        ]

        let progress = TodoQuery.todayProgress(tasks, on: now, calendar: calendar)
        XCTAssertEqual(progress.total, 2)
        XCTAssertEqual(progress.completed, 1)
        XCTAssertEqual(progress.open, 1)
        XCTAssertEqual(progress.fraction, 0.5, accuracy: 0.0001)
    }

    func testTodayProgressCountsWorkCompletedTodayEvenWithoutADueDate() {
        let task = TodoTask(
            title: "Unplanned but done",
            isCompleted: true,
            completedAt: TestCalendar.date(2026, 11, 25, 8, 0)
        )

        let progress = TodoQuery.todayProgress([task], on: now, calendar: calendar)
        XCTAssertEqual(progress.total, 1)
        XCTAssertEqual(progress.completed, 1)
    }

    func testAnEmptyDayReadsAsCompleteRatherThanZero() {
        let progress = TodoQuery.todayProgress([], on: now, calendar: calendar)
        XCTAssertEqual(progress.total, 0)
        XCTAssertEqual(progress.fraction, 1)
    }

    // MARK: Categories

    func testCategoriesAreDeduplicatedSortedAndTrimmed() {
        let tasks = [
            TodoTask(title: "A", category: "Work"),
            TodoTask(title: "B", category: " work "),
            TodoTask(title: "C", category: "Admin"),
            TodoTask(title: "D", category: "   "),
            TodoTask(title: "E", category: nil)
        ]

        XCTAssertEqual(TodoQuery.categories(in: tasks), ["Admin", "Work", "work"])
    }

    // MARK: Task value semantics

    func testTogglingCompletionStampsAndClearsTheCompletionDate() {
        let task = TodoTask(title: "Toggle me")

        let done = task.togglingCompletion(at: now)
        XCTAssertTrue(done.isCompleted)
        XCTAssertEqual(done.completedAt, now)

        let reopened = done.togglingCompletion(at: now.addingTimeInterval(60))
        XCTAssertFalse(reopened.isCompleted)
        XCTAssertNil(reopened.completedAt)
    }

    func testCompletedWorkIsNeverOverdue() {
        let task = TodoTask(
            title: "Late but done",
            isCompleted: true,
            dueDate: TestCalendar.date(2026, 11, 1, 9, 0)
        )
        XCTAssertFalse(task.isOverdue(at: now))
    }
}
