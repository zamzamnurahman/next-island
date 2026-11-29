import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandPomodoro

@MainActor
final class PomodoroModuleTests: XCTestCase {

    private var sessionStore: InMemorySessionStore!
    private var preferences: InMemoryPreferencesStore!
    private var notifications: StubNotificationScheduler!
    private var clock: TestClock!

    override func setUp() async throws {
        try await super.setUp()
        sessionStore = InMemorySessionStore()
        preferences = InMemoryPreferencesStore()
        notifications = StubNotificationScheduler()
        clock = TestClock(now: TestClock.date(2026, 11, 25, 9, 0))
    }

    private func makeViewModel() -> PomodoroViewModel {
        PomodoroViewModel(
            sessionStore: sessionStore,
            preferences: preferences,
            notifications: notifications,
            clock: clock.reader
        )
    }

    // MARK: Running the clock

    func testStartingArmsTheClockAndPersistsIt() {
        let viewModel = makeViewModel()
        viewModel.start()

        XCTAssertTrue(viewModel.isRunning)
        XCTAssertEqual(
            preferences.activePomodoroSession?.runState,
            .running(endsAt: clock.now.addingTimeInterval(25 * 60))
        )
    }

    func testTheCountdownFollowsTheWallClockWithNoTicking() {
        let viewModel = makeViewModel()
        viewModel.start()

        clock.advance(by: 10 * 60)
        XCTAssertEqual(viewModel.remaining(at: clock.now), 15 * 60, accuracy: 0.001)
        XCTAssertEqual(viewModel.progress(at: clock.now), 0.4, accuracy: 0.001)
    }

    func testPausingAndResumingKeepsTheRemainingTime() {
        let viewModel = makeViewModel()
        viewModel.start()

        clock.advance(by: 10 * 60)
        viewModel.pause()
        XCTAssertTrue(viewModel.isPaused)

        clock.advance(by: 60 * 60)
        XCTAssertEqual(viewModel.remaining(at: clock.now), 15 * 60, accuracy: 0.001)

        viewModel.start()
        XCTAssertTrue(viewModel.isRunning)
        XCTAssertEqual(viewModel.remaining(at: clock.now), 15 * 60, accuracy: 0.001)
    }

    // MARK: Notifications

    func testStartingArmsOneCompletionAlertForTheRightMoment() throws {
        let viewModel = makeViewModel()
        viewModel.start()

        let request = try XCTUnwrap(notifications.request(withID: "nexisland.pomodoro.phaseComplete"))
        XCTAssertEqual(request.fireDate, clock.now.addingTimeInterval(25 * 60))
        XCTAssertTrue(request.title.localizedCaseInsensitiveContains("focus"))
    }

    func testPausingCancelsTheAlertSoItCannotFireEarly() {
        let viewModel = makeViewModel()
        viewModel.start()
        viewModel.pause()

        XCTAssertTrue(notifications.cancelled.contains("nexisland.pomodoro.phaseComplete"))
        XCTAssertNil(notifications.request(withID: "nexisland.pomodoro.phaseComplete"))
    }

    // MARK: Recording

    func testCompletingAFocusSessionRecordsItAndUpdatesTodaysStatistics() {
        let viewModel = makeViewModel()
        viewModel.start()
        clock.advance(by: 25 * 60)
        viewModel.completeNow()

        XCTAssertEqual(sessionStore.recorded.count, 1)
        XCTAssertEqual(sessionStore.recorded.first?.phase, .focus)
        XCTAssertEqual(viewModel.todayStats.focusSessions, 1)
        XCTAssertEqual(viewModel.todayStats.focusTime, 25 * 60, accuracy: 0.001)
        XCTAssertEqual(viewModel.phase, .shortBreak)
    }

    func testSkippingRecordsTheTimeSpentButNotASession() {
        let viewModel = makeViewModel()
        viewModel.start()
        clock.advance(by: 6 * 60)
        viewModel.skip()

        XCTAssertEqual(sessionStore.recorded.count, 1)
        XCTAssertEqual(viewModel.todayStats.focusSessions, 0)
        XCTAssertEqual(viewModel.todayStats.focusTime, 6 * 60, accuracy: 0.001)
    }

    func testResettingDoesNotRecordAnything() {
        let viewModel = makeViewModel()
        viewModel.start()
        clock.advance(by: 60)
        viewModel.reset()

        XCTAssertTrue(sessionStore.recorded.isEmpty)
        XCTAssertTrue(viewModel.isIdle)
    }

    // MARK: Surviving a relaunch

    func testARunningTimerIsPickedUpWhereItLeftOff() {
        let first = makeViewModel()
        first.start()
        clock.advance(by: 5 * 60)

        let relaunched = makeViewModel()
        XCTAssertTrue(relaunched.isRunning)
        XCTAssertEqual(relaunched.remaining(at: clock.now), 20 * 60, accuracy: 0.001)
    }

    func testAPhaseThatEndedWhileTheAppWasClosedIsRecordedAtItsRealEndTime() {
        let first = makeViewModel()
        first.start()
        let endsAt = clock.now.addingTimeInterval(25 * 60)

        // The Mac was off for two hours.
        clock.advance(by: 2 * 60 * 60)
        let relaunched = makeViewModel()

        XCTAssertEqual(sessionStore.recorded.count, 1)
        XCTAssertEqual(
            sessionStore.recorded.first?.endedAt,
            endsAt,
            "Recording it at launch time would put yesterday's work in today's statistics"
        )
        XCTAssertEqual(relaunched.phase, .shortBreak)
        XCTAssertTrue(relaunched.isIdle)
    }

    func testAnUntouchedTimerIsNotWrittenToPreferences() {
        _ = makeViewModel()
        XCTAssertNil(preferences.activePomodoroSession)
    }

    // MARK: Configuration

    func testChangingTheFocusDurationIsPersistedAndAppliedWhenIdle() {
        let viewModel = makeViewModel()
        viewModel.setFocusMinutes(50)

        XCTAssertEqual(preferences.pomodoroConfiguration.focusDuration, 50 * 60, accuracy: 0.001)
        XCTAssertEqual(viewModel.remaining(at: clock.now), 50 * 60, accuracy: 0.001)
    }

    func testChangingADurationMidIntervalLeavesTheRunningCountdownAlone() {
        let viewModel = makeViewModel()
        viewModel.start()
        clock.advance(by: 5 * 60)

        viewModel.setFocusMinutes(50)

        XCTAssertEqual(
            viewModel.remaining(at: clock.now),
            20 * 60,
            accuracy: 0.001,
            "A duration change must not make the clock jump under the user"
        )
    }

    func testTheConfiguredCycleDrivesTheLongBreak() {
        let viewModel = makeViewModel()
        viewModel.setLongBreakInterval(2)

        // Two full focus sessions, each followed by its break.
        for _ in 0..<2 {
            viewModel.start()
            clock.advance(by: viewModel.configuration.duration(of: viewModel.phase))
            viewModel.completeNow()

            if viewModel.phase != .longBreak, viewModel.phase != .focus {
                viewModel.start()
                clock.advance(by: viewModel.configuration.duration(of: viewModel.phase))
                viewModel.completeNow()
            }
        }

        XCTAssertEqual(viewModel.phase, .longBreak)
    }

    // MARK: Cycle reporting

    func testCycleMarkersTrackCompletedFocusSessions() {
        let viewModel = makeViewModel()
        XCTAssertEqual(viewModel.cycleMarkers, [false, false, false, false])

        viewModel.start()
        clock.advance(by: 25 * 60)
        viewModel.completeNow()

        XCTAssertEqual(viewModel.cycleMarkers, [true, false, false, false])
        XCTAssertEqual(viewModel.sessionsUntilLongBreak, 3)
    }

    func testStatusLabelDistinguishesReadyRunningAndPaused() {
        let viewModel = makeViewModel()
        XCTAssertTrue(viewModel.statusLabel.contains("ready"))

        viewModel.start()
        XCTAssertEqual(viewModel.statusLabel, "Focus")

        viewModel.pause()
        XCTAssertTrue(viewModel.statusLabel.contains("paused"))
    }

    // MARK: Module surface

    func testTheCompactAccessoryOnlyAppearsOnceThereIsAClockToWatch() {
        let module = PomodoroModule(
            sessionStore: sessionStore,
            preferences: preferences,
            notifications: notifications
        )
        XCTAssertNil(module.compactAccessory())
    }

    func testTheCompactAccessoryAppearsForARestoredRunningTimer() {
        preferences.activePomodoroSession = PomodoroSession(
            phase: .focus,
            runState: .running(endsAt: Date().addingTimeInterval(600)),
            completedFocusCount: 1,
            startedAt: Date()
        )

        let module = PomodoroModule(
            sessionStore: sessionStore,
            preferences: preferences,
            notifications: notifications
        )
        XCTAssertNotNil(module.compactAccessory())
        XCTAssertEqual(module.compactAccessoryPriority, 10, "A running countdown outranks the other accessories")
    }

    // MARK: Formatting

    func testCountdownFormatting() {
        XCTAssertEqual(TimeInterval(1500).countdownLabel, "25:00")
        XCTAssertEqual(TimeInterval(59).countdownLabel, "0:59")
        XCTAssertEqual(TimeInterval(0).countdownLabel, "0:00")
        XCTAssertEqual(TimeInterval(3661).countdownLabel, "1:01:01")
    }

    func testMinuteFormatting() {
        XCTAssertEqual(TimeInterval(1500).minuteLabel, "25 min")
        XCTAssertEqual(TimeInterval(0).minuteLabel, "0 min")
        XCTAssertEqual(TimeInterval(3900).minuteLabel, "1 h 05 m")
        XCTAssertEqual(TimeInterval(7200).minuteLabel, "2 h")
    }
}
