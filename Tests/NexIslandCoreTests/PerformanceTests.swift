import Foundation
import XCTest
@testable import NexIslandCore

/// Hot paths, at sizes well past real use, against explicit time budgets.
///
/// `measure` blocks report numbers but do not fail without a stored baseline,
/// so each test also asserts a budget. Budgets are generous — about 10× the
/// measured time on an M-series Mac — so they catch an accidental quadratic,
/// not a noisy CI runner.
final class PerformanceTests: XCTestCase {

    private let calendar = TestCalendar.utc
    private let now = TestCalendar.date(2026, 11, 25, 12)

    private func time(_ work: () -> Void) -> Duration {
        let clock = ContinuousClock()
        return clock.measure(work)
    }

    func testFilteringFiveThousandTasks() {
        let tasks = (0..<5_000).map { index in
            TodoTask(
                title: "Task \(index)",
                priority: TaskPriority(rawValue: index % 3)!,
                isCompleted: index % 4 == 0,
                createdAt: now.addingTimeInterval(TimeInterval(-index * 60)),
                dueDate: index % 2 == 0 ? now.addingTimeInterval(TimeInterval((index % 30 - 10) * 86_400)) : nil,
                completedAt: index % 4 == 0 ? now : nil
            )
        }

        let elapsed = time {
            for filter in TodoFilter.allCases {
                _ = TodoQuery.tasks(tasks, matching: filter, on: now, calendar: calendar)
            }
            _ = TodoQuery.todayProgress(tasks, on: now, calendar: calendar)
        }
        XCTAssertLessThan(elapsed, .milliseconds(500), "All four filters over 5,000 tasks")
    }

    func testAMonthOfDenseCalendar() {
        let events = (0..<2_000).map { index in
            let start = now.addingTimeInterval(TimeInterval((index % 60 - 30) * 86_400 + (index % 24) * 3_600))
            return CalendarEvent(id: "\(index)", title: "Event \(index)", startDate: start,
                                 endDate: start.addingTimeInterval(TimeInterval(1_800 + index % 5 * 86_400)))
        }

        let elapsed = time {
            _ = CalendarAgenda.events(events, onDayOf: now, calendar: calendar)
            _ = CalendarAgenda.upcoming(events, after: now, excludingDayOf: now, calendar: calendar)
            _ = CalendarAgenda.nextEvent(in: events, at: now)
            _ = CalendarAgenda.daysWithEvents(in: events, monthOf: now, calendar: calendar)
        }
        XCTAssertLessThan(elapsed, .milliseconds(800), "Every agenda derivation over 2,000 events")
    }

    func testAYearOfFocusSessions() {
        let sessions = (0..<4_000).map { index in
            let end = now.addingTimeInterval(TimeInterval(-index * 7_200))
            return CompletedPomodoroSession(phase: index % 3 == 0 ? .shortBreak : .focus,
                                            startedAt: end.addingTimeInterval(-1_500), endedAt: end,
                                            plannedDuration: 1_500, ranToCompletion: index % 7 != 0)
        }

        let elapsed = time {
            _ = FocusStatistics.week(from: sessions, endingOn: now, calendar: calendar)
            _ = PomodoroDailyStats.summarize(sessions)
        }
        XCTAssertLessThan(elapsed, .milliseconds(800), "Week chart and streak over a year of sessions")
    }

    func testTenThousandClipboardCopies() {
        let elapsed = time {
            var history = ClipboardHistory(capacity: 30)
            for index in 0..<10_000 { history.record("clip \(index % 500)", at: now) }
            XCTAssertEqual(history.entries.count, 30)
        }
        XCTAssertLessThan(elapsed, .milliseconds(500))
    }

    func testSearchingTwoThousandNotes() {
        let notes = (0..<2_000).map { Note(body: "Note \($0)\nmeeting café agenda line \($0 % 17)", createdAt: now) }
        let elapsed = time {
            _ = NoteQuery.search(notes, for: "cafe agenda 3")
        }
        XCTAssertLessThan(elapsed, .milliseconds(500))
    }

    func testAThousandDaysOfPomodoroTransitions() {
        let configuration = PomodoroConfiguration.default
        let elapsed = time {
            var session = PomodoroSession.idleFocus
            var clock = now
            for _ in 0..<20_000 {
                session = PomodoroEngine.start(session, at: clock, configuration: configuration)
                clock += configuration.duration(of: session.phase)
                session = PomodoroEngine.complete(session, at: clock, configuration: configuration).session
            }
        }
        XCTAssertLessThan(elapsed, .milliseconds(500), "20,000 phase transitions")
    }

    func testLayoutIsCheapEnoughToRecomputeEveryFrame() {
        let screen = ScreenSnapshot(id: "1", displayName: "", frame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
                                    visibleFrame: .zero, safeAreaTopInset: 38, auxiliaryTopLeftWidth: 791,
                                    auxiliaryTopRightWidth: 788, isBuiltIn: true, backingScaleFactor: 2, menuBarThickness: 22)
        let elapsed = time {
            for _ in 0..<10_000 {
                let geometry = NotchGeometryResolver.geometry(for: screen)
                _ = PanelLayout.panelFrame(for: .expanded, geometry: geometry)
            }
        }
        // 10,000 resolutions well inside one 60 Hz frame budget per call.
        XCTAssertLessThan(elapsed, .milliseconds(200))
    }

    func testDailySummaryMeasured() {
        let tasks = (0..<1_000).map { TodoTask(title: "\($0)", dueDate: now.addingTimeInterval(TimeInterval($0 % 10) * 3_600)) }
        measure(metrics: [XCTClockMetric()]) {
            _ = DailySummary.make(tasks: tasks, sessions: [], events: nil, now: now, calendar: calendar)
        }
    }
}
