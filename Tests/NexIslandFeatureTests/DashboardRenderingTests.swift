import AppKit
@testable import NexIslandCalendar
@testable import NexIslandMusic
import NexIslandCore
@testable import NexIslandPomodoro
import NexIslandShell
@testable import NexIslandTodo
import SwiftUI
import XCTest

/// Renders the real SwiftUI bodies off-screen.
///
/// Pure-domain tests cannot catch a crash inside a `body` — a duplicate
/// `ForEach` identity, a force-unwrap, a binding into a stale value. These
/// mount each surface in a borderless window and force a layout and a draw, so
/// those failures show up here rather than on the user's notch.
@MainActor
final class DashboardRenderingTests: XCTestCase {

    private var preferences: InMemoryPreferencesStore!
    private var taskStore: InMemoryTaskStore!
    private var sessionStore: InMemorySessionStore!
    private var notifications: StubNotificationScheduler!
    private var calendarProvider: StubCalendarProvider!

    override func setUp() async throws {
        try await super.setUp()
        _ = NSApplication.shared
        preferences = InMemoryPreferencesStore()
        taskStore = InMemoryTaskStore()
        sessionStore = InMemorySessionStore()
        notifications = StubNotificationScheduler()
        calendarProvider = StubCalendarProvider()
    }

    // MARK: Harness

    /// Rasterises the view, which forces SwiftUI to evaluate its whole body
    /// tree. `ImageRenderer` is used rather than a hosted window because it
    /// needs no window server session and leaves nothing behind between tests.
    private func render(
        _ view: some View,
        size: CGSize = CGSize(width: 700, height: 360),
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let renderer = ImageRenderer(
            content: view
                .islandTheme(.dark)
                .frame(width: size.width, height: size.height)
        )
        renderer.scale = 2

        XCTAssertNotNil(renderer.nsImage, "The view produced no output", file: file, line: line)
    }

    private func makeIslandViewModel(
        geometry: NotchGeometry? = nil,
        state: IslandState = .expanded
    ) -> IslandViewModel {
        let viewModel = IslandViewModel(metrics: .default, theme: .dark)
        viewModel.state = state
        viewModel.geometry = geometry ?? Self.notchedGeometry

        viewModel.modules.register(
            TodoModule(store: taskStore, preferences: preferences)
        )
        viewModel.modules.register(
            CalendarModule(provider: calendarProvider, notifications: notifications)
        )
        viewModel.modules.register(
            PomodoroModule(
                sessionStore: sessionStore,
                preferences: preferences,
                notifications: notifications
            )
        )
        return viewModel
    }

    private static var notchedGeometry: NotchGeometry {
        let screen = ScreenSnapshot(
            id: "1",
            displayName: "Built-in Retina Display",
            frame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            visibleFrame: CGRect(x: 0, y: 0, width: 1800, height: 1131),
            safeAreaTopInset: 38,
            auxiliaryTopLeftWidth: 791,
            auxiliaryTopRightWidth: 788,
            isBuiltIn: true,
            backingScaleFactor: 2,
            menuBarThickness: 22
        )
        return NotchGeometryResolver.geometry(for: screen)
    }

    // MARK: Island chrome

    func testTheCompactBarRendersOnNotchedHardware() {
        let viewModel = makeIslandViewModel(state: .compact)
        render(IslandRootView(viewModel: viewModel), size: CGSize(width: 453, height: 38))
    }

    func testTheCompactBarRendersOnAMacWithoutANotch() {
        let screen = ScreenSnapshot(
            id: "2",
            displayName: "Studio Display",
            frame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1416),
            safeAreaTopInset: 0,
            auxiliaryTopLeftWidth: nil,
            auxiliaryTopRightWidth: nil,
            isBuiltIn: false,
            backingScaleFactor: 2,
            menuBarThickness: 24
        )
        let viewModel = makeIslandViewModel(
            geometry: NotchGeometryResolver.geometry(for: screen),
            state: .compact
        )
        render(IslandRootView(viewModel: viewModel), size: CGSize(width: 220, height: 30))
    }

    func testTheDashboardRendersWithEveryModuleRegistered() {
        render(IslandRootView(viewModel: makeIslandViewModel()))
    }

    func testTheDashboardRendersWithNoModulesAtAll() {
        let viewModel = IslandViewModel(metrics: .default, theme: .dark)
        viewModel.state = .expanded
        viewModel.geometry = Self.notchedGeometry
        render(IslandRootView(viewModel: viewModel))
    }

    func testEveryModuleTabRendersWhenSelected() {
        let viewModel = makeIslandViewModel()
        for module in viewModel.modules.modules {
            viewModel.selectModule(id: module.id)
            render(IslandRootView(viewModel: viewModel))
        }
    }

    // MARK: Tasks

    func testTheTaskListRendersAcrossEveryFilterAndState() {
        let now = Date()
        taskStore = InMemoryTaskStore(tasks: [
            TodoTask(title: "Due today", priority: .high, dueDate: now.addingTimeInterval(3600), category: "Work"),
            TodoTask(title: "Overdue", priority: .low, dueDate: now.addingTimeInterval(-86400)),
            TodoTask(title: "Next week", dueDate: now.addingTimeInterval(7 * 86400)),
            TodoTask(title: "Undated with notes", details: "A longer note to wrap."),
            TodoTask(title: "Finished", isCompleted: true, completedAt: now)
        ])

        let module = TodoModule(store: taskStore, preferences: preferences)
        for filter in TodoFilter.allCases {
            preferences.todoFilter = filter
            render(TodoModule(store: taskStore, preferences: preferences).expandedContent())
        }
        render(module.expandedContent())
    }

    func testTheInlineTaskEditorRenders() {
        let task = TodoTask(title: "Editable", details: "Notes", priority: .high, dueDate: Date(), category: "Work")
        taskStore = InMemoryTaskStore(tasks: [task])

        let viewModel = TodoViewModel(store: taskStore, preferences: preferences)
        viewModel.editingTaskID = task.id
        render(TodoWidgetView(viewModel: viewModel))
    }

    func testTheTaskListRendersItsEmptyStates() {
        for filter in TodoFilter.allCases {
            preferences.todoFilter = filter
            render(TodoModule(store: taskStore, preferences: preferences).expandedContent())
        }
    }

    func testTheTaskErrorBannerRenders() {
        taskStore.failureToThrow = CocoaError(.fileReadUnknown)
        render(TodoModule(store: taskStore, preferences: preferences).expandedContent())
    }

    // MARK: Calendar

    func testTheCalendarRendersEveryAccessState() {
        let states: [CalendarAccess] = [
            .notDetermined,
            .denied,
            .restricted,
            .writeOnly,
            .unavailable(reason: "needs a bundle")
        ]

        for state in states {
            let provider = StubCalendarProvider()
            provider.access = state
            provider.isAvailable = state != .unavailable(reason: "needs a bundle")
            render(CalendarModule(provider: provider, notifications: notifications).expandedContent())
        }
    }

    func testTheCalendarRendersAnAgendaAndTheMonthGrid() {
        let now = Date()
        calendarProvider.storedEvents = [
            CalendarEvent(
                id: "1",
                title: "All-day offsite",
                startDate: Calendar.current.startOfDay(for: now),
                endDate: Calendar.current.startOfDay(for: now).addingTimeInterval(86400),
                isAllDay: true,
                calendarTitle: "Work",
                calendarColor: .init(red: 0.2, green: 0.5, blue: 0.9)
            ),
            CalendarEvent(
                id: "2",
                title: "In progress",
                startDate: now.addingTimeInterval(-600),
                endDate: now.addingTimeInterval(1800),
                location: "Room 3",
                calendarTitle: "Work"
            ),
            CalendarEvent(
                id: "3",
                title: "Tomorrow",
                startDate: now.addingTimeInterval(86400),
                endDate: now.addingTimeInterval(86400 + 3600),
                calendarTitle: "Personal"
            )
        ]

        let viewModel = CalendarViewModel(provider: calendarProvider, notifications: notifications)
        render(CalendarWidgetView(viewModel: viewModel))

        viewModel.mode = .month
        render(CalendarWidgetView(viewModel: viewModel))

        viewModel.mode = .agenda
        viewModel.beginComposing()
        render(CalendarWidgetView(viewModel: viewModel))
    }

    // MARK: Pomodoro

    func testThePomodoroDashboardRendersInEveryRunState() {
        let viewModel = PomodoroViewModel(
            sessionStore: sessionStore,
            preferences: preferences,
            notifications: notifications
        )

        render(PomodoroWidgetView(viewModel: viewModel))

        viewModel.start()
        render(PomodoroWidgetView(viewModel: viewModel))

        viewModel.pause()
        render(PomodoroWidgetView(viewModel: viewModel))

        viewModel.isShowingSettings = true
        render(PomodoroWidgetView(viewModel: viewModel))
    }

    func testThePomodoroDashboardRendersEveryPhase() {
        for phase in PomodoroPhase.allCases {
            preferences.activePomodoroSession = PomodoroSession(
                phase: phase,
                runState: .running(endsAt: Date().addingTimeInterval(300)),
                completedFocusCount: 2,
                startedAt: Date()
            )
            let viewModel = PomodoroViewModel(
                sessionStore: sessionStore,
                preferences: preferences,
                notifications: notifications
            )
            render(PomodoroWidgetView(viewModel: viewModel))
        }
    }

    // MARK: Music

    func testTheMusicDashboardRendersEveryState() {
        let playing = NowPlaying(
            source: .spotify, trackID: "1", title: "A fairly long track title that wraps",
            artist: "Artist", album: "Album", duration: 240, position: 30, state: .playing,
            artworkData: Data([0x00, 0x01])  // not an image: exercises the fallback
        )

        let states: [(StubMusicProvider, NowPlaying?)] = [
            (StubMusicProvider(.appleMusic, status: .notInstalled), nil),
            (StubMusicProvider(.appleMusic, status: .notRunning), nil),
            (StubMusicProvider(.appleMusic, status: .stopped), nil),
            (StubMusicProvider(.spotify, status: .active, automation: .granted), playing),
            (StubMusicProvider(.spotify, status: .active, automation: .notDetermined), playing),
            (StubMusicProvider(.spotify, status: .active, automation: .denied), playing)
        ]

        for (provider, track) in states {
            let viewModel = MusicViewModel(providers: [provider])
            if let track { provider.broadcast(track) }
            render(MusicWidgetView(viewModel: viewModel))
        }

        var paused = playing
        paused.state = .paused
        paused.duration = 0
        let provider = StubMusicProvider(.appleMusic)
        let viewModel = MusicViewModel(providers: [provider])
        provider.broadcast(paused)
        render(MusicWidgetView(viewModel: viewModel))
        render(MusicCompactAccessory(track: playing), size: CGSize(width: 60, height: 20))
    }

    // MARK: Compact accessories

    func testCompactAccessoriesRenderInPriorityOrder() {
        taskStore = InMemoryTaskStore(tasks: [TodoTask(title: "Today", dueDate: Date())])
        preferences.activePomodoroSession = PomodoroSession(
            phase: .focus,
            runState: .running(endsAt: Date().addingTimeInterval(600)),
            startedAt: Date()
        )

        let viewModel = makeIslandViewModel(state: .compact)
        let accessories = viewModel.compactAccessories()

        XCTAssertEqual(accessories.first?.id, "pomodoro", "A running countdown comes first")
        XCTAssertEqual(accessories.count, 2, "The shoulders beside the notch hold two at most")

        render(IslandRootView(viewModel: viewModel), size: CGSize(width: 453, height: 38))
    }
}
