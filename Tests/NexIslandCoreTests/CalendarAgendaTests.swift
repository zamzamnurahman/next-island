import Foundation
import XCTest
@testable import NexIslandCore

final class CalendarAgendaTests: XCTestCase {

    private let calendar = TestCalendar.utc
    private let now = TestCalendar.date(2026, 11, 25, 12, 0)

    private func event(
        _ title: String,
        from start: Date,
        minutes: Int = 60,
        isAllDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: title,
            title: title,
            startDate: start,
            endDate: start.addingTimeInterval(TimeInterval(minutes * 60)),
            isAllDay: isAllDay,
            calendarTitle: "Work"
        )
    }

    // MARK: Day membership

    func testAnEventRunningPastMidnightAppearsOnBothDays() {
        let overnight = event("Deploy window", from: TestCalendar.date(2026, 11, 25, 23, 0), minutes: 180)

        XCTAssertTrue(overnight.occurs(onDayOf: TestCalendar.date(2026, 11, 25, 8, 0), calendar: calendar))
        XCTAssertTrue(overnight.occurs(onDayOf: TestCalendar.date(2026, 11, 26, 8, 0), calendar: calendar))
        XCTAssertFalse(overnight.occurs(onDayOf: TestCalendar.date(2026, 11, 27, 8, 0), calendar: calendar))
    }

    func testTodaysAgendaPutsAllDayEventsFirstThenChronologically() {
        let events = [
            event("Standup", from: TestCalendar.date(2026, 11, 25, 9, 30), minutes: 15),
            event("Public holiday", from: TestCalendar.date(2026, 11, 25, 0, 0), minutes: 1440, isAllDay: true),
            event("Review", from: TestCalendar.date(2026, 11, 25, 14, 0))
        ]

        let agenda = CalendarAgenda.events(events, onDayOf: now, calendar: calendar)
        XCTAssertEqual(agenda.map(\.title), ["Public holiday", "Standup", "Review"])
    }

    func testTodaysAgendaKeepsEventsThatHaveAlreadyFinished() {
        // The day's agenda is a record of the day, not a to-do list.
        let finished = event("Early call", from: TestCalendar.date(2026, 11, 25, 8, 0))
        let agenda = CalendarAgenda.events([finished], onDayOf: now, calendar: calendar)
        XCTAssertEqual(agenda.count, 1)
    }

    // MARK: Upcoming

    func testUpcomingSkipsTodayAndAnythingAlreadyOver() {
        let events = [
            event("Later today", from: TestCalendar.date(2026, 11, 25, 16, 0)),
            event("Yesterday", from: TestCalendar.date(2026, 11, 24, 16, 0)),
            event("Tomorrow", from: TestCalendar.date(2026, 11, 26, 10, 0)),
            event("Next week", from: TestCalendar.date(2026, 12, 2, 10, 0))
        ]

        let upcoming = CalendarAgenda.upcoming(
            events,
            after: now,
            excludingDayOf: now,
            calendar: calendar
        )

        XCTAssertEqual(upcoming.map(\.title), ["Tomorrow", "Next week"])
    }

    func testUpcomingRespectsItsLimit() {
        let events = (1...10).map {
            event("Day \($0)", from: TestCalendar.date(2026, 12, $0, 10, 0))
        }

        let upcoming = CalendarAgenda.upcoming(events, after: now, limit: 3, calendar: calendar)
        XCTAssertEqual(upcoming.count, 3)
        XCTAssertEqual(upcoming.first?.title, "Day 1")
    }

    // MARK: Next event

    func testNextEventPrefersWhateverIsInProgress() {
        let inProgress = event("Running now", from: TestCalendar.date(2026, 11, 25, 11, 30))
        let soon = event("Soon", from: TestCalendar.date(2026, 11, 25, 13, 0))

        let next = CalendarAgenda.nextEvent(in: [soon, inProgress], at: now)
        XCTAssertEqual(next?.title, "Running now")
        XCTAssertTrue(inProgress.isInProgress(at: now))
    }

    func testNextEventIgnoresAllDayEntries() {
        let allDay = event("Public holiday", from: TestCalendar.date(2026, 11, 25, 0, 0), minutes: 1440, isAllDay: true)
        let meeting = event("Meeting", from: TestCalendar.date(2026, 11, 25, 15, 0))

        let next = CalendarAgenda.nextEvent(in: [allDay, meeting], at: now)
        XCTAssertEqual(next?.title, "Meeting", "A day-long entry is not something to count down to")
    }

    func testNextEventIsNilWhenEverythingHasFinished() {
        let past = event("Done", from: TestCalendar.date(2026, 11, 25, 8, 0))
        XCTAssertNil(CalendarAgenda.nextEvent(in: [past], at: now))
    }

    func testTimeUntilStartGoesNegativeOnceAnEventHasBegun() {
        let started = event("Started", from: TestCalendar.date(2026, 11, 25, 11, 0))
        XCTAssertEqual(CalendarAgenda.timeUntilStart(of: started, at: now), -3600, accuracy: 0.001)
    }

    // MARK: Month markers

    func testMonthMarkersCoverEveryDayAMultiDayEventTouches() {
        let conference = event("Conference", from: TestCalendar.date(2026, 11, 10, 9, 0), minutes: 60 * 24 * 3)

        let days = CalendarAgenda.daysWithEvents(
            in: [conference],
            monthOf: TestCalendar.date(2026, 11, 1),
            calendar: calendar
        )

        XCTAssertEqual(days, [10, 11, 12, 13])
    }

    func testMonthMarkersIgnoreOtherMonths() {
        let october = event("October", from: TestCalendar.date(2026, 10, 15, 9, 0))
        let november = event("November", from: TestCalendar.date(2026, 11, 15, 9, 0))

        let days = CalendarAgenda.daysWithEvents(
            in: [october, november],
            monthOf: TestCalendar.date(2026, 11, 1),
            calendar: calendar
        )

        XCTAssertEqual(days, [15])
    }

    func testMonthMarkersClipAnEventStartingInThePreviousMonth() {
        let spanning = event("Spanning", from: TestCalendar.date(2026, 10, 30, 9, 0), minutes: 60 * 24 * 4)

        let days = CalendarAgenda.daysWithEvents(
            in: [spanning],
            monthOf: TestCalendar.date(2026, 11, 1),
            calendar: calendar
        )

        XCTAssertEqual(days, [1, 2, 3])
    }

    // MARK: Access state

    func testOnlyFullAccessAllowsReading() {
        XCTAssertTrue(CalendarAccess.fullAccess.canRead)
        XCTAssertFalse(CalendarAccess.writeOnly.canRead)
        XCTAssertFalse(CalendarAccess.denied.canRead)
        XCTAssertFalse(CalendarAccess.unavailable(reason: "no bundle").canRead)
    }

    func testWriteOnlyAccessStillAllowsCreatingEvents() {
        XCTAssertTrue(CalendarAccess.writeOnly.canCreateEvents)
        XCTAssertTrue(CalendarAccess.fullAccess.canCreateEvents)
        XCTAssertFalse(CalendarAccess.notDetermined.canCreateEvents)
    }
}
