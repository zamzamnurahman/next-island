import Foundation
import XCTest
@testable import NexIslandCore

final class PomodoroEngineTests: XCTestCase {

    private let configuration = PomodoroConfiguration.default
    private let start = TestCalendar.date(2026, 11, 25, 9, 0)

    // MARK: Reading the clock

    func testIdlePhaseReportsItsFullDuration() {
        let remaining = PomodoroEngine.remaining(
            in: .idleFocus,
            at: start,
            configuration: configuration
        )
        XCTAssertEqual(remaining, 25 * 60, accuracy: 0.001)
    }

    func testRemainingIsDerivedFromTheWallClockNotFromTicks() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)

        // Ten minutes later — no ticks, no timer, just a later date.
        let remaining = PomodoroEngine.remaining(
            in: running,
            at: start.addingTimeInterval(10 * 60),
            configuration: configuration
        )
        XCTAssertEqual(remaining, 15 * 60, accuracy: 0.001)
    }

    func testRemainingNeverGoesNegative() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let remaining = PomodoroEngine.remaining(
            in: running,
            at: start.addingTimeInterval(60 * 60),
            configuration: configuration
        )
        XCTAssertEqual(remaining, 0, accuracy: 0.001)
    }

    func testProgressIsClampedToZeroAndOne() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)

        XCTAssertEqual(PomodoroEngine.progress(in: running, at: start, configuration: configuration), 0, accuracy: 0.001)
        XCTAssertEqual(
            PomodoroEngine.progress(in: running, at: start.addingTimeInterval(12.5 * 60), configuration: configuration),
            0.5,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PomodoroEngine.progress(in: running, at: start.addingTimeInterval(90 * 60), configuration: configuration),
            1,
            accuracy: 0.001
        )
    }

    func testWakeUpDateExistsOnlyWhileRunning() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        XCTAssertEqual(PomodoroEngine.wakeUpDate(for: running), start.addingTimeInterval(25 * 60))

        let paused = PomodoroEngine.pause(running, at: start, configuration: configuration)
        XCTAssertNil(PomodoroEngine.wakeUpDate(for: paused))
        XCTAssertNil(PomodoroEngine.wakeUpDate(for: .idleFocus))
    }

    // MARK: Pause and resume

    func testPauseKeepsTheSecondsThatWereLeft() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let paused = PomodoroEngine.pause(
            running,
            at: start.addingTimeInterval(10 * 60),
            configuration: configuration
        )

        XCTAssertEqual(paused.runState, .paused(remaining: 15 * 60))
    }

    func testResumeRestartsFromWhereItStoppedNotFromTheOldEndDate() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let paused = PomodoroEngine.pause(
            running,
            at: start.addingTimeInterval(10 * 60),
            configuration: configuration
        )

        // Resumed an hour later: there should still be fifteen minutes left.
        let resumedAt = start.addingTimeInterval(70 * 60)
        let resumed = PomodoroEngine.resume(paused, at: resumedAt, configuration: configuration)

        XCTAssertEqual(resumed.runState, .running(endsAt: resumedAt.addingTimeInterval(15 * 60)))
        XCTAssertEqual(
            PomodoroEngine.remaining(in: resumed, at: resumedAt, configuration: configuration),
            15 * 60,
            accuracy: 0.001
        )
    }

    func testResumeKeepsTheOriginalStartDateSoTheRecordStaysHonest() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let paused = PomodoroEngine.pause(running, at: start.addingTimeInterval(60), configuration: configuration)
        let resumed = PomodoroEngine.resume(paused, at: start.addingTimeInterval(600), configuration: configuration)

        XCTAssertEqual(resumed.startedAt, start)
    }

    func testStartingAnAlreadyRunningPhaseChangesNothing() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let again = PomodoroEngine.start(running, at: start.addingTimeInterval(300), configuration: configuration)
        XCTAssertEqual(again, running)
    }

    func testPausingAnIdlePhaseChangesNothing() {
        XCTAssertEqual(
            PomodoroEngine.pause(.idleFocus, at: start, configuration: configuration),
            .idleFocus
        )
    }

    // MARK: Reset

    func testResetReturnsToAFullPhaseWithoutLosingTheCycle() {
        var session = PomodoroSession(phase: .focus, completedFocusCount: 3)
        session = PomodoroEngine.start(session, at: start, configuration: configuration)

        let reset = PomodoroEngine.reset(session)

        XCTAssertEqual(reset.runState, .idle)
        XCTAssertNil(reset.startedAt)
        XCTAssertEqual(reset.completedFocusCount, 3, "Resetting one interval must not discard three finished ones")
        XCTAssertEqual(
            PomodoroEngine.remaining(in: reset, at: start, configuration: configuration),
            25 * 60,
            accuracy: 0.001
        )
    }

    // MARK: Completion

    func testIsFinishedOnlyOnceTheEndDateHasArrived() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        XCTAssertFalse(PomodoroEngine.isFinished(running, at: start.addingTimeInterval(24 * 60)))
        XCTAssertTrue(PomodoroEngine.isFinished(running, at: start.addingTimeInterval(25 * 60)))
    }

    func testCompletingAFocusSessionCountsItAndOffersAShortBreak() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let advance = PomodoroEngine.complete(
            running,
            at: start.addingTimeInterval(25 * 60),
            configuration: configuration
        )

        XCTAssertEqual(advance.session.completedFocusCount, 1)
        XCTAssertEqual(advance.session.phase, .shortBreak)
        XCTAssertEqual(advance.session.runState, .idle)
        XCTAssertEqual(advance.completed?.phase, .focus)
        XCTAssertEqual(advance.completed?.ranToCompletion, true)
        XCTAssertEqual(advance.completed?.startedAt, start)
    }

    func testTheFourthFocusSessionLeadsIntoTheLongBreak() {
        var session = PomodoroSession(phase: .focus, completedFocusCount: 3)
        session = PomodoroEngine.start(session, at: start, configuration: configuration)

        let advance = PomodoroEngine.complete(
            session,
            at: start.addingTimeInterval(25 * 60),
            configuration: configuration
        )

        XCTAssertEqual(advance.session.completedFocusCount, 4)
        XCTAssertEqual(advance.session.phase, .longBreak)
    }

    func testFinishingTheLongBreakStartsTheCycleAgain() {
        var session = PomodoroSession(phase: .longBreak, completedFocusCount: 4)
        session = PomodoroEngine.start(session, at: start, configuration: configuration)

        let advance = PomodoroEngine.complete(
            session,
            at: start.addingTimeInterval(15 * 60),
            configuration: configuration
        )

        XCTAssertEqual(advance.session.phase, .focus)
        XCTAssertEqual(advance.session.completedFocusCount, 0)
    }

    func testAFullCycleReachesTheLongBreakExactlyOnce() {
        var session = PomodoroSession.idleFocus
        var now = start
        var phases: [PomodoroPhase] = []

        for _ in 0..<8 {
            session = PomodoroEngine.start(session, at: now, configuration: configuration)
            now = now.addingTimeInterval(configuration.duration(of: session.phase))
            let advance = PomodoroEngine.complete(session, at: now, configuration: configuration)
            session = advance.session
            phases.append(advance.completed?.phase ?? .focus)
        }

        XCTAssertEqual(phases, [
            .focus, .shortBreak,
            .focus, .shortBreak,
            .focus, .shortBreak,
            .focus, .longBreak
        ])
    }

    func testAutoAdvanceStartsTheNextPhaseImmediately() {
        var configuration = PomodoroConfiguration.default
        configuration.autoAdvance = true

        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let endsAt = start.addingTimeInterval(25 * 60)
        let advance = PomodoroEngine.complete(running, at: endsAt, configuration: configuration)

        XCTAssertEqual(advance.session.phase, .shortBreak)
        XCTAssertEqual(advance.session.runState, .running(endsAt: endsAt.addingTimeInterval(5 * 60)))
    }

    // MARK: Skipping

    func testSkippingDoesNotCountTowardsTheCycle() {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let advance = PomodoroEngine.skip(
            running,
            at: start.addingTimeInterval(5 * 60),
            configuration: configuration
        )

        XCTAssertEqual(advance.session.completedFocusCount, 0)
        XCTAssertEqual(advance.session.phase, .shortBreak)
        XCTAssertEqual(advance.session.runState, .idle)
    }

    func testASkippedIntervalIsStillRecordedButMarkedIncomplete() throws {
        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let advance = PomodoroEngine.skip(
            running,
            at: start.addingTimeInterval(5 * 60),
            configuration: configuration
        )

        let record = try XCTUnwrap(advance.completed)
        XCTAssertFalse(record.ranToCompletion)
        XCTAssertEqual(record.actualDuration, 5 * 60, accuracy: 0.001)
        XCTAssertEqual(record.plannedDuration, 25 * 60, accuracy: 0.001)
    }

    func testNothingIsRecordedForAPhaseThatWasNeverStarted() {
        let advance = PomodoroEngine.skip(.idleFocus, at: start, configuration: configuration)
        XCTAssertNil(advance.completed)
    }

    // MARK: Cycle reporting

    func testSessionsUntilLongBreakCountsDownAcrossTheCycle() {
        for completed in 0..<4 {
            let session = PomodoroSession(completedFocusCount: completed)
            XCTAssertEqual(
                PomodoroEngine.sessionsUntilLongBreak(session, configuration: configuration),
                4 - completed
            )
        }
    }

    func testAnIntervalOfOneMeansEveryBreakIsALongOne() {
        var configuration = PomodoroConfiguration.default
        configuration.longBreakInterval = 1

        let running = PomodoroEngine.start(.idleFocus, at: start, configuration: configuration)
        let advance = PomodoroEngine.complete(
            running,
            at: start.addingTimeInterval(25 * 60),
            configuration: configuration
        )

        XCTAssertEqual(advance.session.phase, .longBreak)
    }

    func testConfigurationRejectsAZeroInterval() {
        let configuration = PomodoroConfiguration(longBreakInterval: 0)
        XCTAssertEqual(configuration.longBreakInterval, 1)
    }

    // MARK: Statistics

    func testDailyStatsSeparateFocusFromBreaksAndIgnoreSkippedSessions() {
        let sessions = [
            CompletedPomodoroSession(
                phase: .focus,
                startedAt: start,
                endedAt: start.addingTimeInterval(25 * 60),
                plannedDuration: 25 * 60,
                ranToCompletion: true
            ),
            CompletedPomodoroSession(
                phase: .focus,
                startedAt: start,
                endedAt: start.addingTimeInterval(5 * 60),
                plannedDuration: 25 * 60,
                ranToCompletion: false
            ),
            CompletedPomodoroSession(
                phase: .shortBreak,
                startedAt: start,
                endedAt: start.addingTimeInterval(5 * 60),
                plannedDuration: 5 * 60,
                ranToCompletion: true
            )
        ]

        let stats = PomodoroDailyStats.summarize(sessions)
        XCTAssertEqual(stats.focusSessions, 1)
        XCTAssertEqual(stats.focusTime, 30 * 60, accuracy: 0.001)
        XCTAssertEqual(stats.breakTime, 5 * 60, accuracy: 0.001)
    }

    func testEmptyStatsAreZero() {
        XCTAssertEqual(PomodoroDailyStats.summarize([]), .empty)
    }
}
