import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandCalendar

@MainActor
final class CalendarModuleTests: XCTestCase {

    private var provider: StubCalendarProvider!
    private var notifications: StubNotificationScheduler!
    private var clock: TestClock!

    override func setUp() async throws {
        try await super.setUp()
        provider = StubCalendarProvider()
        notifications = StubNotificationScheduler()
        clock = TestClock(now: TestClock.date(2026, 11, 25, 12, 0))
    }

    private func makeViewModel() -> CalendarViewModel {
        CalendarViewModel(
            provider: provider,
            notifications: notifications,
            calendar: TestClock.calendar,
            clock: clock.reader
        )
    }

    private func event(_ title: String, at start: Date, minutes: Int = 60, isAllDay: Bool = false) -> CalendarEvent {
        CalendarEvent(
            id: title,
            title: title,
            startDate: start,
            endDate: start.addingTimeInterval(TimeInterval(minutes * 60)),
            isAllDay: isAllDay,
            calendarTitle: "Work"
        )
    }

    // MARK: Loading

    func testOneQueryFeedsTodayUpcomingAndTheMonthGrid() {
        provider.storedEvents = [
            event("Standup", at: TestClock.date(2026, 11, 25, 9, 30), minutes: 15),
            event("Review", at: TestClock.date(2026, 11, 25, 15, 0)),
            event("Tomorrow", at: TestClock.date(2026, 11, 26, 10, 0))
        ]

        let viewModel = makeViewModel()

        XCTAssertEqual(provider.queryCount, 1, "The whole dashboard comes from a single EventKit query")
        XCTAssertEqual(viewModel.todayEvents.map(\.title), ["Standup", "Review"])
        XCTAssertEqual(viewModel.upcomingEvents.map(\.title), ["Tomorrow"])
        XCTAssertEqual(viewModel.daysWithEvents, [25, 26])
    }

    func testAnExternalCalendarChangeRefreshesTheDashboard() {
        let viewModel = makeViewModel()
        XCTAssertTrue(viewModel.events.isEmpty)

        provider.storedEvents = [event("Added elsewhere", at: TestClock.date(2026, 11, 25, 16, 0))]
        provider.simulateExternalChange()

        XCTAssertEqual(viewModel.events.map(\.title), ["Added elsewhere"])
    }

    // MARK: Access states

    func testWithoutReadAccessNothingIsFetchedAndNothingIsShown() {
        provider.access = .notDetermined
        provider.storedEvents = [event("Private", at: TestClock.date(2026, 11, 25, 13, 0))]

        let viewModel = makeViewModel()

        XCTAssertEqual(provider.queryCount, 0)
        XCTAssertTrue(viewModel.events.isEmpty)
        XCTAssertNil(viewModel.errorMessage, "Not having been asked yet is not an error")
    }

    func testGrantingAccessLoadsTheCalendar() async {
        provider.access = .notDetermined
        provider.accessToGrant = .fullAccess
        provider.storedEvents = [event("Meeting", at: TestClock.date(2026, 11, 25, 13, 0))]

        let viewModel = makeViewModel()
        await viewModel.requestAccess()

        XCTAssertEqual(viewModel.access, .fullAccess)
        XCTAssertEqual(viewModel.events.map(\.title), ["Meeting"])
    }

    func testADeclinedPromptLeavesTheModuleInTheDeniedState() async {
        provider.access = .notDetermined
        provider.accessToGrant = .denied

        let viewModel = makeViewModel()
        await viewModel.requestAccess()

        XCTAssertEqual(viewModel.access, .denied)
        XCTAssertTrue(viewModel.events.isEmpty)
    }

    func testAnUnavailableProviderIsReportedRatherThanRetried() {
        provider.isAvailable = false
        provider.access = .unavailable(reason: "needs a bundle")

        let viewModel = makeViewModel()

        XCTAssertFalse(viewModel.isAvailable)
        XCTAssertEqual(provider.queryCount, 0)
    }

    // MARK: Countdown

    func testTheNextEventIsTheSoonestNonAllDayEvent() throws {
        provider.storedEvents = [
            event("Holiday", at: TestClock.date(2026, 11, 25, 0, 0), minutes: 1440, isAllDay: true),
            event("Later", at: TestClock.date(2026, 11, 25, 17, 0)),
            event("Soon", at: TestClock.date(2026, 11, 25, 13, 0))
        ]

        let viewModel = makeViewModel()
        let next = try XCTUnwrap(viewModel.nextEvent)

        XCTAssertEqual(next.title, "Soon")
        XCTAssertEqual(try XCTUnwrap(viewModel.timeUntilNextEvent(at: clock.now)), 3600, accuracy: 0.001)
    }

    func testCountdownWording() {
        let viewModel = makeViewModel()
        XCTAssertEqual(viewModel.countdownLabel(seconds: 0), "now")
        XCTAssertEqual(viewModel.countdownLabel(seconds: 30), "in under a minute")
        XCTAssertEqual(viewModel.countdownLabel(seconds: 12 * 60), "in 12 min")
        XCTAssertEqual(viewModel.countdownLabel(seconds: 3 * 3600), "in 3 h")
        XCTAssertEqual(viewModel.countdownLabel(seconds: 3 * 3600 + 20 * 60), "in 3 h 20 m")
        XCTAssertEqual(viewModel.countdownLabel(seconds: 48 * 3600), "in 2 days")
    }

    // MARK: Reminders

    func testASingleReminderIsArmedForTheNextEvent() throws {
        provider.storedEvents = [event("Design review", at: TestClock.date(2026, 11, 25, 14, 0))]

        let viewModel = makeViewModel()
        _ = viewModel

        let request = try XCTUnwrap(notifications.request(withID: "nexisland.calendar.nextEvent"))
        XCTAssertEqual(request.title, "Design review")
        XCTAssertEqual(request.fireDate, TestClock.date(2026, 11, 25, 13, 55))
    }

    func testNoReminderIsArmedForAnEventAlreadyInsideTheLeadTime() {
        provider.storedEvents = [event("Starting now", at: TestClock.date(2026, 11, 25, 12, 2))]

        let viewModel = makeViewModel()
        _ = viewModel

        XCTAssertNil(notifications.request(withID: "nexisland.calendar.nextEvent"))
        XCTAssertTrue(notifications.cancelled.contains("nexisland.calendar.nextEvent"))
    }

    func testTheReminderIsRetargetedWhenTheNextEventChanges() throws {
        provider.storedEvents = [event("Later", at: TestClock.date(2026, 11, 25, 17, 0))]
        let viewModel = makeViewModel()

        provider.storedEvents.append(event("Sooner", at: TestClock.date(2026, 11, 25, 13, 0)))
        viewModel.refresh()

        let request = try XCTUnwrap(notifications.request(withID: "nexisland.calendar.nextEvent"))
        XCTAssertEqual(request.title, "Sooner")
    }

    // MARK: Creating events

    func testTheComposerCreatesAnEventAndReloads() throws {
        let viewModel = makeViewModel()
        viewModel.beginComposing()
        viewModel.draftTitle = "  One-to-one  "
        viewModel.draftDurationMinutes = 45

        viewModel.createDraftEvent()

        XCTAssertEqual(provider.createdEvents.count, 1)
        let created = try XCTUnwrap(provider.createdEvents.first)
        XCTAssertEqual(created.title, "One-to-one")
        XCTAssertEqual(created.end.timeIntervalSince(created.start), 45 * 60, accuracy: 0.001)
        XCTAssertFalse(viewModel.isComposing)
        XCTAssertEqual(viewModel.events.map(\.title), ["One-to-one"])
    }

    func testTheComposerIgnoresABlankTitle() {
        let viewModel = makeViewModel()
        viewModel.beginComposing()
        viewModel.draftTitle = "   "
        viewModel.createDraftEvent()

        XCTAssertTrue(provider.createdEvents.isEmpty)
        XCTAssertTrue(viewModel.isComposing, "The composer stays open so the user can fix it")
    }

    func testTheDraftStartIsRoundedToTheNextHalfHour() {
        clock = TestClock(now: TestClock.date(2026, 11, 25, 12, 7))
        let viewModel = makeViewModel()
        viewModel.beginComposing()

        XCTAssertEqual(TestClock.calendar.component(.minute, from: viewModel.draftStart), 30)
        XCTAssertEqual(TestClock.calendar.component(.hour, from: viewModel.draftStart), 12)
    }

    func testCreatingWithoutPermissionIsReportedToTheUser() {
        provider.access = .notDetermined
        let viewModel = makeViewModel()
        viewModel.draftTitle = "Nope"
        viewModel.createDraftEvent()

        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertTrue(provider.createdEvents.isEmpty)
    }

    // MARK: Month navigation

    func testMonthNavigationMovesTheVisibleMonthAndRefetches() {
        let viewModel = makeViewModel()
        let queriesAfterLoad = provider.queryCount

        viewModel.showMonth(offsetBy: 1)

        XCTAssertEqual(TestClock.calendar.component(.month, from: viewModel.visibleMonth), 12)
        XCTAssertGreaterThan(provider.queryCount, queriesAfterLoad)
    }

    func testTheMonthGridIsPaddedToWholeWeeks() {
        let viewModel = makeViewModel()
        let cells = viewModel.monthGridDays

        XCTAssertEqual(cells.count % 7, 0, "A ragged grid reflows between months")
        XCTAssertEqual(cells.compactMap { $0 }.count, 30, "November has 30 days")
    }

    func testSelectingADayFiltersItsEvents() {
        provider.storedEvents = [
            event("On the 26th", at: TestClock.date(2026, 11, 26, 10, 0)),
            event("On the 27th", at: TestClock.date(2026, 11, 27, 10, 0))
        ]
        let viewModel = makeViewModel()

        viewModel.select(day: TestClock.date(2026, 11, 27))
        XCTAssertEqual(viewModel.selectedDayEvents.map(\.title), ["On the 27th"])
    }

    func testWeekdaySymbolsStartOnTheCalendarsFirstWeekday() {
        let viewModel = makeViewModel()
        XCTAssertEqual(viewModel.weekdaySymbols.count, 7)
    }

    // MARK: Module surface

    func testTheCompactAccessoryStaysQuietForDistantEvents() {
        provider.storedEvents = [event("Next week", at: TestClock.date(2026, 12, 2, 10, 0))]
        let module = CalendarModule(provider: provider, notifications: notifications)

        XCTAssertNil(module.compactAccessory(), "An event days away does not need notch space")
    }

    func testTheModuleIdentifiesItselfForTheDashboard() {
        let module = CalendarModule(provider: provider, notifications: notifications)
        XCTAssertEqual(module.id, "calendar")
        XCTAssertEqual(module.title, "Calendar")
    }
}
