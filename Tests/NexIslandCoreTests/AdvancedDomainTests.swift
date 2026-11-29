import Foundation
import XCTest
@testable import NexIslandCore

final class WeatherDomainTests: XCTestCase {

    func testWMOCodesMapToConditions() {
        XCTAssertEqual(WeatherCondition(wmoCode: 0), .clear)
        XCTAssertEqual(WeatherCondition(wmoCode: 2), .partlyCloudy)
        XCTAssertEqual(WeatherCondition(wmoCode: 48), .fog)
        XCTAssertEqual(WeatherCondition(wmoCode: 65), .heavyRain)
        XCTAssertEqual(WeatherCondition(wmoCode: 82), .showers)
        XCTAssertEqual(WeatherCondition(wmoCode: 99), .thunderstorm)
        XCTAssertEqual(WeatherCondition(wmoCode: 1234), .unknown)
    }

    func testNightSkiesGetNightSymbols() {
        XCTAssertEqual(WeatherCondition.clear.systemImage(isDay: false), "moon.stars.fill")
        XCTAssertEqual(WeatherCondition.clear.systemImage(isDay: true), "sun.max.fill")
        XCTAssertEqual(WeatherCondition.rain.systemImage(isDay: false), "cloud.rain.fill")
    }

    func testReportsGoStaleAfterHalfAnHour() {
        let fetched = Date(timeIntervalSince1970: 1_000_000)
        let report = WeatherReport(location: .init(id: 1, name: "X", latitude: 0, longitude: 0), unit: .celsius,
                                   fetchedAt: fetched, temperature: 20, condition: .clear, isDay: true)
        XCTAssertFalse(report.isStale(at: fetched.addingTimeInterval(29 * 60)))
        XCTAssertTrue(report.isStale(at: fetched.addingTimeInterval(31 * 60)))
    }

    func testUpcomingHoursSkipThePast() {
        let now = Date(timeIntervalSince1970: 10 * 3600)
        let hours = (0..<24).map { HourlyForecast(time: Date(timeIntervalSince1970: TimeInterval($0 * 3600)), temperature: Double($0), condition: .clear) }
        let report = WeatherReport(location: .init(id: 1, name: "X", latitude: 0, longitude: 0), unit: .celsius,
                                   fetchedAt: now, temperature: 0, condition: .clear, isDay: true, hourly: hours)
        let upcoming = report.upcomingHours(from: now, count: 3)
        XCTAssertEqual(upcoming.map(\.temperature), [10, 11, 12])
    }

    func testLocationNamesSkipBlanksAndRepeats() {
        XCTAssertEqual(WeatherLocation(id: 1, name: "Singapore", region: "Singapore", country: "Singapore", latitude: 0, longitude: 0).displayName, "Singapore")
    }

    func testTemperatureRoundsForDisplay() {
        XCTAssertEqual(WeatherReport.format(24.5), "25°")
        XCTAssertEqual(WeatherReport.format(-0.4), "0°")
    }

    func testUnitFollowsTheRegion() {
        XCTAssertEqual(TemperatureUnit.preferred(for: Locale(identifier: "en_US")), .fahrenheit)
        XCTAssertEqual(TemperatureUnit.preferred(for: Locale(identifier: "id_ID")), .celsius)
    }
}

final class NoteDomainTests: XCTestCase {

    func testTheFirstLineIsTheTitle() {
        let note = Note(body: "\n  Shopping list  \nmilk\neggs")
        XCTAssertEqual(note.title, "Shopping list")
        XCTAssertEqual(note.preview, "milk eggs")
        XCTAssertEqual(Note(body: "   ").title, "New note")
        XCTAssertTrue(Note(body: " \n ").isEmpty)
    }

    func testLongTitlesAreTrimmed() {
        let note = Note(body: String(repeating: "a", count: 100))
        XCTAssertEqual(note.title.count, 61)
        XCTAssertTrue(note.title.hasSuffix("…"))
    }

    func testPinnedFirstThenMostRecent() {
        let base = Date(timeIntervalSince1970: 0)
        let old = Note(body: "old", createdAt: base, updatedAt: base)
        let new = Note(body: "new", createdAt: base, updatedAt: base.addingTimeInterval(10))
        let pinned = Note(body: "pinned", createdAt: base, updatedAt: base.addingTimeInterval(-10), isPinned: true)
        XCTAssertEqual(NoteQuery.sorted([old, new, pinned]).map(\.body), ["pinned", "new", "old"])
    }

    func testSearchMatchesEveryWordIgnoringCaseAndAccents() {
        let notes = [Note(body: "Café meeting notes"), Note(body: "Meeting agenda"), Note(body: "Groceries")]
        XCTAssertEqual(NoteQuery.search(notes, for: "cafe MEETING").map(\.body), ["Café meeting notes"])
        XCTAssertEqual(NoteQuery.search(notes, for: "  ").count, 3)
    }
}

final class SystemMetricsTests: XCTestCase {

    private func sample(at seconds: TimeInterval, busy: UInt64, idle: UInt64, rx: UInt64 = 0, tx: UInt64 = 0) -> SystemSample {
        SystemSample(
            timestamp: Date(timeIntervalSince1970: seconds),
            cpu: .init(user: busy, system: 0, idle: idle, nice: 0),
            memoryUsed: 8_000_000_000, memoryTotal: 16_000_000_000,
            battery: nil, networkBytesIn: rx, networkBytesOut: tx
        )
    }

    func testTheFirstSampleHasNoRates() {
        let snapshot = SystemMetricsCalculator.snapshot(previous: nil, current: sample(at: 0, busy: 100, idle: 100))
        XCTAssertNil(snapshot.cpuUsage)
        XCTAssertNil(snapshot.downloadRate)
        XCTAssertEqual(snapshot.memoryFraction, 0.5, accuracy: 0.0001)
    }

    func testCPUUsageIsTheBusyShareOfTicksBetweenSamples() {
        let snapshot = SystemMetricsCalculator.snapshot(
            previous: sample(at: 0, busy: 1000, idle: 9000),
            current: sample(at: 2, busy: 1250, idle: 9750)
        )
        XCTAssertEqual(snapshot.cpuUsage ?? -1, 0.25, accuracy: 0.0001)
    }

    func testNetworkRatesArePerSecond() {
        let snapshot = SystemMetricsCalculator.snapshot(
            previous: sample(at: 0, busy: 0, idle: 0, rx: 1_000, tx: 0),
            current: sample(at: 2, busy: 0, idle: 0, rx: 5_000, tx: 600)
        )
        XCTAssertEqual(snapshot.downloadRate ?? -1, 2_000, accuracy: 0.001)
        XCTAssertEqual(snapshot.uploadRate ?? -1, 300, accuracy: 0.001)
    }

    func testAWrappedCounterReadsAsZeroNotASpike() {
        let snapshot = SystemMetricsCalculator.snapshot(
            previous: sample(at: 0, busy: 0, idle: 0, rx: 4_000_000_000),
            current: sample(at: 1, busy: 0, idle: 0, rx: 10)
        )
        XCTAssertEqual(snapshot.downloadRate, 0)
    }

    func testByteFormatting() {
        XCTAssertEqual(SystemMetricsCalculator.formatBytes(512), "512 B")
        XCTAssertEqual(SystemMetricsCalculator.formatBytes(1_500), "1.5 KB")
        XCTAssertEqual(SystemMetricsCalculator.formatBytes(16_000_000_000), "16.0 GB")
        XCTAssertEqual(SystemMetricsCalculator.formatRate(250_000), "250 KB/s")
    }

    func testRollingSeriesKeepsTheNewest() {
        var series = RollingSeries(capacity: 3)
        for value in 1...5 { series.append(Double(value)) }
        XCTAssertEqual(series.values, [3, 4, 5])
    }

    func testBatteryLevelIsClamped() {
        XCTAssertEqual(SystemSample.Battery(level: 1.4, isCharging: false, isOnACPower: false).level, 1)
    }
}

final class ClipboardHistoryTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 0)

    func testNewestFirstAndDuplicatesMoveUp() {
        var history = ClipboardHistory()
        history.record("a", at: now)
        history.record("b", at: now)
        history.record("a", at: now)
        XCTAssertEqual(history.ordered.map(\.text), ["a", "b"])
    }

    func testBlankAndHugeClipsAreRefused() {
        var history = ClipboardHistory()
        XCTAssertFalse(history.record("   \n", at: now))
        XCTAssertFalse(history.record(String(repeating: "x", count: ClipboardHistory.maximumLength + 1), at: now))
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testCapacityEvictsTheOldestUnpinnedClip() {
        var history = ClipboardHistory(capacity: 2)
        history.record("keep", at: now)
        history.togglePin(history.entries[0].id)
        history.record("one", at: now)
        history.record("two", at: now)
        XCTAssertEqual(Set(history.entries.map(\.text)), ["keep", "two"], "A pinned clip is never evicted")
    }

    func testRecopyingAPinnedClipKeepsItsPin() {
        var history = ClipboardHistory()
        history.record("x", at: now)
        history.togglePin(history.entries[0].id)
        history.record("x", at: now)
        XCTAssertTrue(history.entries[0].isPinned)
    }

    func testClearKeepsPins() {
        var history = ClipboardHistory()
        history.record("a", at: now)
        history.record("b", at: now)
        history.togglePin(history.entries.first { $0.text == "a" }!.id)
        history.clearUnpinned()
        XCTAssertEqual(history.entries.map(\.text), ["a"])
    }

    func testPreviewCollapsesWhitespace() {
        XCTAssertEqual(ClipboardEntry(text: "a\n\n  b\tc", copiedAt: now).preview, "a b c")
    }
}

final class InsightsDomainTests: XCTestCase {

    private let calendar = TestCalendar.utc
    private let today = TestCalendar.date(2026, 11, 25, 15, 0)

    private func focus(daysAgo: Int, minutes: Double = 25, completed: Bool = true) -> CompletedPomodoroSession {
        let end = calendar.date(byAdding: .day, value: -daysAgo, to: TestCalendar.date(2026, 11, 25, 10, 0))!
        return CompletedPomodoroSession(phase: .focus, startedAt: end.addingTimeInterval(-minutes * 60), endedAt: end,
                                        plannedDuration: 1500, ranToCompletion: completed)
    }

    func testTheWeekHasSevenDaysOldestFirstIncludingEmptyOnes() {
        let week = FocusStatistics.week(from: [focus(daysAgo: 0), focus(daysAgo: 0), focus(daysAgo: 3)], endingOn: today, calendar: calendar)
        XCTAssertEqual(week.days.count, 7)
        XCTAssertTrue(calendar.isDate(week.days.last!.date, inSameDayAs: today))
        XCTAssertEqual(week.days.last?.sessions, 2)
        XCTAssertEqual(week.days[3].sessions, 1)
        XCTAssertEqual(week.days[0].focusTime, 0)
        XCTAssertEqual(week.totalFocus, 75 * 60, accuracy: 0.001)
        XCTAssertEqual(week.best.map { calendar.isDate($0.date, inSameDayAs: today) }, true)
    }

    func testBreaksDoNotCountAsFocus() {
        let rest = CompletedPomodoroSession(phase: .shortBreak, startedAt: today.addingTimeInterval(-300), endedAt: today, plannedDuration: 300, ranToCompletion: true)
        XCTAssertEqual(FocusStatistics.week(from: [rest], endingOn: today, calendar: calendar).totalFocus, 0)
    }

    func testStreakCountsBackFromToday() {
        let sessions = [focus(daysAgo: 0), focus(daysAgo: 1), focus(daysAgo: 2), focus(daysAgo: 4)]
        XCTAssertEqual(FocusStatistics.streak(from: sessions, today: today, calendar: calendar), 3)
    }

    func testAStreakSurvivesTodayNotHavingStarted() {
        let sessions = [focus(daysAgo: 1), focus(daysAgo: 2)]
        XCTAssertEqual(FocusStatistics.streak(from: sessions, today: today, calendar: calendar), 2)
    }

    func testSkippedSessionsDoNotKeepAStreakAlive() {
        XCTAssertEqual(FocusStatistics.streak(from: [focus(daysAgo: 0, completed: false)], today: today, calendar: calendar), 0)
        XCTAssertEqual(FocusStatistics.streak(from: [focus(daysAgo: 2)], today: today, calendar: calendar), 0)
    }

    func testPriorAverageExcludesToday() {
        let week = FocusStatistics.week(from: [focus(daysAgo: 1, minutes: 60), focus(daysAgo: 0, minutes: 600)], endingOn: today, calendar: calendar)
        XCTAssertEqual(week.priorAverage, 600, accuracy: 0.001)
    }

    func testTheDailySummaryCombinesEveryFeature() {
        let tasks = [
            TodoTask(title: "Done", isCompleted: true, dueDate: TestCalendar.date(2026, 11, 25, 9, 0), completedAt: TestCalendar.date(2026, 11, 25, 9, 0)),
            TodoTask(title: "Open", dueDate: TestCalendar.date(2026, 11, 25, 18, 0)),
            TodoTask(title: "Late", dueDate: TestCalendar.date(2026, 11, 20, 9, 0))
        ]
        let events = [
            CalendarEvent(id: "a", title: "Morning", startDate: TestCalendar.date(2026, 11, 25, 9, 0), endDate: TestCalendar.date(2026, 11, 25, 10, 0)),
            CalendarEvent(id: "b", title: "Review", startDate: TestCalendar.date(2026, 11, 25, 16, 0), endDate: TestCalendar.date(2026, 11, 25, 17, 0))
        ]

        let summary = DailySummary.make(tasks: tasks, sessions: [focus(daysAgo: 0), focus(daysAgo: 1)], events: events, now: today, calendar: calendar)

        XCTAssertEqual(summary.tasksCompleted, 1)
        XCTAssertEqual(summary.tasksOpen, 2)
        XCTAssertEqual(summary.tasksOverdue, 1)
        XCTAssertEqual(summary.focusSessions, 1)
        XCTAssertEqual(summary.eventsTotal, 2)
        XCTAssertEqual(summary.eventsRemaining, 1)
        XCTAssertEqual(summary.nextEvent?.title, "Review")
        XCTAssertEqual(summary.headline, "1 task done · 1 focus session · 1 event to go")
    }

    func testWithoutCalendarAccessCalendarFiguresAreAbsentNotZero() {
        let summary = DailySummary.make(tasks: [], sessions: [], events: nil, now: today, calendar: calendar)
        XCTAssertNil(summary.eventsTotal)
        XCTAssertEqual(summary.headline, "A clear day so far")
    }
}
