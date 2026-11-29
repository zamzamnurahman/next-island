import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandPersistence

@MainActor
final class PreferencesStoreTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "NexIslandTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        try await super.tearDown()
    }

    func testDefaultsMatchTheProductPlan() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        let configuration = store.pomodoroConfiguration

        XCTAssertEqual(configuration.focusDuration, 25 * 60, accuracy: 0.001)
        XCTAssertEqual(configuration.shortBreakDuration, 5 * 60, accuracy: 0.001)
        XCTAssertEqual(configuration.longBreakDuration, 15 * 60, accuracy: 0.001)
        XCTAssertEqual(configuration.longBreakInterval, 4)
    }

    func testConfigurationRoundTrips() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        var configuration = PomodoroConfiguration()
        configuration.focusDuration = 50 * 60
        configuration.longBreakInterval = 3
        configuration.autoAdvance = true

        store.pomodoroConfiguration = configuration

        let reloaded = UserDefaultsPreferencesStore(defaults: defaults).pomodoroConfiguration
        XCTAssertEqual(reloaded, configuration)
    }

    func testRunningTimerSurvivesARelaunch() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        let endsAt = Date(timeIntervalSince1970: 1_764_460_000)
        let session = PomodoroSession(
            phase: .focus,
            runState: .running(endsAt: endsAt),
            completedFocusCount: 2,
            startedAt: endsAt.addingTimeInterval(-1500)
        )

        store.activePomodoroSession = session

        let reloaded = UserDefaultsPreferencesStore(defaults: defaults).activePomodoroSession
        XCTAssertEqual(reloaded, session)
        XCTAssertEqual(reloaded?.runState, .running(endsAt: endsAt))
    }

    func testClearingTheActiveSessionRemovesIt() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        store.activePomodoroSession = PomodoroSession()
        store.activePomodoroSession = nil

        XCTAssertNil(UserDefaultsPreferencesStore(defaults: defaults).activePomodoroSession)
    }

    func testUnreadableStoredValueFallsBackToTheDefault() {
        defaults.set(Data("not json".utf8), forKey: "pomodoro.configuration")
        let store = UserDefaultsPreferencesStore(defaults: defaults)

        XCTAssertEqual(store.pomodoroConfiguration, .default)
        // The bad value is discarded rather than re-read on every launch.
        XCTAssertNil(defaults.data(forKey: "pomodoro.configuration"))
    }

    func testDashboardSelectionAndFilterRoundTrip() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        store.selectedModuleID = "pomodoro"
        store.todoFilter = .upcoming

        let reloaded = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertEqual(reloaded.selectedModuleID, "pomodoro")
        XCTAssertEqual(reloaded.todoFilter, .upcoming)
    }

    func testTodoFilterDefaultsToToday() {
        XCTAssertEqual(UserDefaultsPreferencesStore(defaults: defaults).todoFilter, .today)
    }
}
