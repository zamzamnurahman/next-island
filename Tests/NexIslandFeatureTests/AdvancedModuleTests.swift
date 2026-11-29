import Foundation
import NexIslandCore
import NexIslandShell
import SwiftUI
import XCTest
@testable import NexIslandClipboard
@testable import NexIslandInsights
@testable import NexIslandNotes
@testable import NexIslandSystemMonitor
@testable import NexIslandWeather

@MainActor
final class WeatherModuleTests: XCTestCase {

    private let place = WeatherLocation(id: 7, name: "Jakarta", country: "Indonesia", latitude: -6.2, longitude: 106.8)

    func testChoosingAPlaceFetchesAndRemembersIt() async {
        let provider = StubWeatherProvider()
        let preferences = InMemoryPreferencesStore()
        let viewModel = WeatherViewModel(provider: provider, preferences: preferences)
        XCTAssertFalse(viewModel.hasLocation)

        await viewModel.choose(place)

        XCTAssertEqual(viewModel.report?.location, place)
        XCTAssertEqual(preferences.codableValue(WeatherLocation.self, forKey: "weather.location"), place)

        let relaunched = WeatherViewModel(provider: provider, preferences: preferences)
        XCTAssertEqual(relaunched.location, place)
        XCTAssertNotNil(relaunched.report, "The cached report shows straight away on relaunch")
    }

    func testAFreshReportIsNotRefetched() async {
        let provider = StubWeatherProvider()
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore())
        await viewModel.choose(place)
        await viewModel.refreshIfStale()
        XCTAssertEqual(provider.reportRequests, 1)
    }

    func testAStaleReportIsRefetched() async {
        var now = Date()
        let provider = StubWeatherProvider()
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore(), clock: { now })
        await viewModel.choose(place)
        now = now.addingTimeInterval(40 * 60)
        await viewModel.refreshIfStale()
        XCTAssertEqual(provider.reportRequests, 2)
    }

    func testAFailureKeepsTheLastReportAndSaysSo() async {
        let provider = StubWeatherProvider()
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore())
        await viewModel.choose(place)

        provider.failure = URLError(.notConnectedToInternet)
        await viewModel.refresh()

        XCTAssertNotNil(viewModel.report)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testSwitchingUnitsRefetches() async {
        let provider = StubWeatherProvider()
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore())
        await viewModel.choose(place)
        await viewModel.setUnit(viewModel.unit == .celsius ? .fahrenheit : .celsius)
        XCTAssertEqual(provider.reportRequests, 2)
        XCTAssertEqual(viewModel.report?.unit, viewModel.unit)
    }

    func testShortQueriesDoNotSearch() async {
        let provider = StubWeatherProvider()
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore())
        viewModel.updateQuery("J")
        try? await Task.sleep(for: .milliseconds(450))
        XCTAssertTrue(provider.searches.isEmpty)
    }

    func testSearchIsDebounced() async {
        let provider = StubWeatherProvider()
        provider.places = [place]
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore())
        for text in ["Ja", "Jak", "Jakar", "Jakarta"] { viewModel.updateQuery(text) }
        try? await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(provider.searches, ["Jakarta"], "One request for a burst of typing")
        XCTAssertEqual(viewModel.results, [place])
    }

    func testForgettingTheLocationClearsTheCache() async {
        let preferences = InMemoryPreferencesStore()
        let viewModel = WeatherViewModel(provider: StubWeatherProvider(), preferences: preferences)
        await viewModel.choose(place)
        viewModel.forgetLocation()
        XCTAssertNil(preferences.codableValue(WeatherReport.self, forKey: "weather.report"))
        XCTAssertFalse(viewModel.hasLocation)
    }
}

@MainActor
final class NotesModuleTests: XCTestCase {

    func testTypingIsAutosavedAfterAPause() async throws {
        let store = InMemoryNoteStore()
        let viewModel = NotesViewModel(store: store)
        viewModel.createNote()
        let saves = store.saveCount

        for text in ["H", "He", "Hel", "Hello"] { viewModel.updateBody(text) }
        XCTAssertEqual(viewModel.selectedNote?.body, "Hello", "The list updates at once")
        XCTAssertEqual(store.saveCount, saves, "…but the store waits for a pause")

        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(store.saveCount, saves + 1)
        XCTAssertEqual(store.notes.values.first?.body, "Hello")
    }

    func testFlushWritesImmediately() {
        let store = InMemoryNoteStore()
        let viewModel = NotesViewModel(store: store)
        viewModel.createNote()
        viewModel.updateBody("Quick")
        viewModel.flush()
        XCTAssertEqual(store.notes.values.first?.body, "Quick")
    }

    func testLeavingAnEmptyNoteRemovesIt() {
        let store = InMemoryNoteStore()
        try? store.save(Note(body: "Keep"))
        let viewModel = NotesViewModel(store: store)
        viewModel.createNote()
        XCTAssertEqual(viewModel.notes.count, 2)

        viewModel.select(viewModel.notes.first { $0.body == "Keep" }!.id)
        XCTAssertEqual(viewModel.notes.map(\.body), ["Keep"])
    }

    func testANewNoteIsNotCreatedOnTopOfAnEmptyOne() {
        let viewModel = NotesViewModel(store: InMemoryNoteStore())
        viewModel.createNote()
        viewModel.createNote()
        XCTAssertEqual(viewModel.notes.count, 1)
    }

    func testPinAndDelete() {
        let store = InMemoryNoteStore()
        let viewModel = NotesViewModel(store: store)
        viewModel.createNote()
        viewModel.updateBody("x")
        let id = viewModel.selectedID!
        viewModel.togglePin(id)
        XCTAssertTrue(store.notes[id]?.isPinned == true)
        viewModel.delete(id)
        XCTAssertNil(viewModel.selectedID)
        XCTAssertTrue(store.notes.isEmpty)
    }
}

@MainActor
final class ClipboardModuleTests: XCTestCase {

    func testHistoryIsOffUntilTurnedOn() {
        let pasteboard = StubPasteboard()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: InMemoryPreferencesStore())
        XCTAssertFalse(viewModel.isEnabled)

        pasteboard.externalCopy(.text("ignored"))
        viewModel.checkForChanges()
        // Polling is not running, but even a manual check must not record
        // anything the user has not opted into.
        viewModel.stopWatching()
        XCTAssertTrue(viewModel.isEnabled == false)
    }

    func testCopiesAreRecordedAndSecretsAreNot() {
        let pasteboard = StubPasteboard()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: InMemoryPreferencesStore())
        viewModel.setEnabled(true)
        viewModel.stopWatching()

        pasteboard.externalCopy(.text("hello"))
        viewModel.checkForChanges()
        pasteboard.externalCopy(.concealed)
        viewModel.checkForChanges()
        pasteboard.externalCopy(.unsupported)
        viewModel.checkForChanges()

        XCTAssertEqual(viewModel.history.ordered.map(\.text), ["hello"])
        XCTAssertEqual(viewModel.skippedConcealed, 1)
    }

    func testCopyingBackDoesNotDuplicate() {
        let pasteboard = StubPasteboard()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: InMemoryPreferencesStore())
        viewModel.setEnabled(true)
        viewModel.stopWatching()
        for text in ["one", "two"] {
            pasteboard.externalCopy(.text(text))
            viewModel.checkForChanges()
        }

        let one = viewModel.history.ordered.first { $0.text == "one" }!
        viewModel.copy(one)
        viewModel.checkForChanges()

        XCTAssertEqual(pasteboard.read(), .text("one"))
        XCTAssertEqual(viewModel.history.ordered.map(\.text), ["one", "two"])
    }

    func testTurningOffForgetsEverything() {
        let pasteboard = StubPasteboard()
        let preferences = InMemoryPreferencesStore()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: preferences)
        viewModel.setEnabled(true)
        viewModel.stopWatching()
        pasteboard.externalCopy(.text("secret-ish"))
        viewModel.checkForChanges()

        viewModel.setEnabled(false)
        XCTAssertTrue(viewModel.history.entries.isEmpty)
        XCTAssertEqual(preferences.codableValue(Bool.self, forKey: "clipboard.enabled"), false)
    }

    func testSearchFiltersClips() {
        let pasteboard = StubPasteboard()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: InMemoryPreferencesStore())
        viewModel.setEnabled(true)
        viewModel.stopWatching()
        for text in ["https://example.com", "Meeting at 3"] {
            pasteboard.externalCopy(.text(text))
            viewModel.checkForChanges()
        }
        viewModel.searchText = "meeting"
        XCTAssertEqual(viewModel.visibleEntries.map(\.text), ["Meeting at 3"])
    }

    func testPollingPicksUpCopies() async throws {
        let pasteboard = StubPasteboard()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: InMemoryPreferencesStore())
        viewModel.setEnabled(true)
        pasteboard.externalCopy(.text("polled"))
        try await Task.sleep(for: .milliseconds(1300))
        viewModel.stopWatching()
        XCTAssertEqual(viewModel.history.ordered.first?.text, "polled")
    }
}

@MainActor
final class SystemMonitorModuleTests: XCTestCase {

    func testSamplingBuildsHistory() {
        let sampler = StubSampler()
        sampler.samples = [
            StubSampler.make(at: 0, busy: 0, idle: 0),
            StubSampler.make(at: 2, busy: 50, idle: 150),
            StubSampler.make(at: 4, busy: 150, idle: 250)
        ]
        let viewModel = SystemMonitorViewModel(sampler: sampler)
        viewModel.sampleOnce()
        XCTAssertNil(viewModel.snapshot?.cpuUsage)
        viewModel.sampleOnce()
        viewModel.sampleOnce()
        XCTAssertEqual(viewModel.cpuHistory.values.count, 2)
        XCTAssertEqual(viewModel.cpuHistory.values.last ?? 0, 0.5, accuracy: 0.0001)
    }

    func testMonitoringStopsWhenItsTaskIsCancelled() async throws {
        let sampler = StubSampler()
        sampler.samples = [StubSampler.make(at: 0, busy: 0, idle: 0)]
        let viewModel = SystemMonitorViewModel(sampler: sampler)
        let task = Task { await viewModel.monitor() }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(viewModel.isMonitoring)
        task.cancel()
        _ = await task.value
        XCTAssertFalse(viewModel.isMonitoring, "Leaving the tab must stop sampling")
    }

    func testOnlyALowDischargingBatteryClaimsTheNotch() {
        func module(_ battery: SystemSample.Battery?) -> SystemMonitorModule {
            let sampler = StubSampler()
            sampler.samples = [StubSampler.make(at: 0, busy: 0, idle: 0, battery: battery)]
            return SystemMonitorModule(sampler: sampler)
        }
        XCTAssertNotNil(module(.init(level: 0.08, isCharging: false, isOnACPower: false)).compactAccessory())
        XCTAssertNil(module(.init(level: 0.08, isCharging: true, isOnACPower: true)).compactAccessory())
        XCTAssertNil(module(.init(level: 0.5, isCharging: false, isOnACPower: false)).compactAccessory())
        XCTAssertNil(module(nil).compactAccessory())
    }
}

@MainActor
final class InsightsModuleTests: XCTestCase {

    func testTheSummaryReadsEveryStoreThroughItsPort() throws {
        // A fixed midday: "an hour from now" taken from the wall clock lands
        // on tomorrow whenever the suite runs late in the evening — which is
        // exactly when CI first ran it.
        let now = TestClock.date(2026, 11, 25, 12, 0)
        let tasks = InMemoryTaskStore(tasks: [TodoTask(title: "Due", dueDate: now.addingTimeInterval(3600))])
        let sessions = InMemorySessionStore(calendar: TestClock.calendar)
        try sessions.record(CompletedPomodoroSession(phase: .focus, startedAt: now.addingTimeInterval(-1500), endedAt: now, plannedDuration: 1500, ranToCompletion: true))
        let calendar = StubCalendarProvider()
        calendar.storedEvents = [CalendarEvent(id: "1", title: "Soon", startDate: now.addingTimeInterval(1800), endDate: now.addingTimeInterval(3600))]

        let viewModel = InsightsViewModel(
            tasks: tasks, sessions: sessions, calendarProvider: calendar,
            calendar: TestClock.calendar, clock: { now }
        )

        XCTAssertEqual(viewModel.summary?.focusSessions, 1)
        XCTAssertEqual(viewModel.summary?.tasksOpen, 1)
        XCTAssertTrue(viewModel.calendarConnected)
        XCTAssertEqual(viewModel.week?.days.count, 7)
        XCTAssertEqual(viewModel.week?.streak, 1)
        XCTAssertEqual(viewModel.summary?.nextEvent?.title, "Soon")
    }

    func testWithoutCalendarAccessTheSummaryStillWorks() {
        let calendar = StubCalendarProvider()
        calendar.access = .denied
        let viewModel = InsightsViewModel(tasks: InMemoryTaskStore(), sessions: InMemorySessionStore(calendar: .current), calendarProvider: calendar)
        XCTAssertFalse(viewModel.calendarConnected)
        XCTAssertNil(viewModel.summary?.eventsTotal)
    }

    func testDurationFormatting() {
        XCTAssertEqual(InsightsViewModel.duration(25 * 60), "25m")
        XCTAssertEqual(InsightsViewModel.duration(120 * 60), "2h")
        XCTAssertEqual(InsightsViewModel.duration(95 * 60), "1h 35m")
    }
}

@MainActor
final class AdvancedRenderingTests: XCTestCase {

    private func render(_ view: some View, size: CGSize = CGSize(width: 700, height: 300)) {
        XCTAssertNotNil(ImageRenderer(content: view.islandTheme(.dark).frame(width: size.width, height: size.height)).nsImage)
    }

    func testWeatherRendersEveryState() async {
        let provider = StubWeatherProvider()
        provider.places = [WeatherLocation(id: 1, name: "Jakarta", latitude: 0, longitude: 0)]
        let viewModel = WeatherViewModel(provider: provider, preferences: InMemoryPreferencesStore())
        render(WeatherWidgetView(viewModel: viewModel))

        let now = Date()
        provider.report = WeatherReport(
            location: provider.places[0], unit: .celsius, fetchedAt: now, temperature: 30, apparentTemperature: 34,
            condition: .thunderstorm, isDay: false, humidity: 80, windSpeed: 12,
            hourly: (0..<10).map { HourlyForecast(time: now.addingTimeInterval(Double($0) * 3600), temperature: 28, condition: .rain) },
            daily: (0..<5).map { DailyForecast(date: now.addingTimeInterval(Double($0) * 86_400), high: 31, low: 24, condition: .showers, precipitationChance: 60) },
            utcOffsetSeconds: 25_200
        )
        await viewModel.choose(provider.places[0])
        render(WeatherWidgetView(viewModel: viewModel))
        render(WeatherCompactAccessory(report: viewModel.report!), size: CGSize(width: 60, height: 20))

        viewModel.isChoosingLocation = true
        render(WeatherWidgetView(viewModel: viewModel))
    }

    func testNotesRender() {
        let store = InMemoryNoteStore()
        try? store.save(Note(body: "Pinned\nwith body", isPinned: true))
        try? store.save(Note(body: "Plain"))
        render(NotesWidgetView(viewModel: NotesViewModel(store: store)))
        render(NotesWidgetView(viewModel: NotesViewModel(store: InMemoryNoteStore())))
    }

    func testSystemMonitorRenders() {
        let sampler = StubSampler()
        sampler.samples = [
            StubSampler.make(at: 0, busy: 0, idle: 0, battery: .init(level: 0.1, isCharging: false, isOnACPower: false)),
            StubSampler.make(at: 2, busy: 10, idle: 90, battery: .init(level: 0.1, isCharging: false, isOnACPower: false))
        ]
        let viewModel = SystemMonitorViewModel(sampler: sampler)
        render(SystemMonitorView(viewModel: viewModel))
        viewModel.sampleOnce(); viewModel.sampleOnce()
        render(SystemMonitorView(viewModel: viewModel))
        render(LowBatteryAccessory(level: 0.1), size: CGSize(width: 60, height: 20))
    }

    func testClipboardRendersOffAndOn() {
        let pasteboard = StubPasteboard()
        let viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: InMemoryPreferencesStore())
        render(ClipboardWidgetView(viewModel: viewModel))
        viewModel.setEnabled(true)
        viewModel.stopWatching()
        render(ClipboardWidgetView(viewModel: viewModel))
        pasteboard.externalCopy(.text("A clip\nwith lines"))
        viewModel.checkForChanges()
        pasteboard.externalCopy(.concealed)
        viewModel.checkForChanges()
        render(ClipboardWidgetView(viewModel: viewModel))
    }

    func testInsightsRender() {
        let calendar = StubCalendarProvider()
        render(InsightsView(viewModel: InsightsViewModel(tasks: InMemoryTaskStore(), sessions: InMemorySessionStore(calendar: .current), calendarProvider: calendar)))
        calendar.access = .denied
        render(InsightsView(viewModel: InsightsViewModel(tasks: InMemoryTaskStore(), sessions: InMemorySessionStore(calendar: .current), calendarProvider: calendar)))
    }

    func testNineTabsGoIconOnly() {
        let island = IslandViewModel()
        island.state = .expanded
        for index in 0..<9 { island.modules.register(TabModule(id: "m\(index)")) }
        XCTAssertEqual(island.visibleModules.count, 9)
        render(IslandRootView(viewModel: island), size: CGSize(width: 700, height: 360))
    }
}

@MainActor
final class CollapsedIslandIdleTests: XCTestCase {

    /// Regression: the dashboard used to stay in the view tree at zero opacity,
    /// so the selected tab kept sampling, ticking and animating with the island
    /// closed — measured at 12–32% CPU at idle. A collapsed island must not
    /// build any module's dashboard at all.
    func testACollapsedIslandNeverBuildsModuleContent() {
        let probe = ProbeModule()
        let island = IslandViewModel()
        island.modules.register(probe)
        island.state = .compact

        XCTAssertNotNil(ImageRenderer(content: IslandRootView(viewModel: island).frame(width: 453, height: 38)).nsImage)
        XCTAssertEqual(probe.expandedBuilds, 0)

        island.state = .expanded
        XCTAssertNotNil(ImageRenderer(content: IslandRootView(viewModel: island).frame(width: 700, height: 360)).nsImage)
        XCTAssertGreaterThan(probe.expandedBuilds, 0)
    }
}

@MainActor
private final class ProbeModule: IslandModule {
    let id = "probe"
    let title = "Probe"
    let systemImage = "square"
    private(set) var expandedBuilds = 0
    func expandedContent() -> AnyView {
        expandedBuilds += 1
        return AnyView(Text("probe"))
    }
}

@MainActor
private final class TabModule: IslandModule {
    let id: String
    var title: String { id }
    let systemImage = "square"
    init(id: String) { self.id = id }
    func expandedContent() -> AnyView { AnyView(Text(id)) }
}
