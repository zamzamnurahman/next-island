import AppKit
import NexIslandCalendar
import NexIslandCore
import NexIslandMusic
import NexIslandMusicBridge
import NexIslandNotch
import NexIslandNotifications
import NexIslandPersistence
import NexIslandPomodoro
import NexIslandShell
import NexIslandTodo
import NexIslandWindow
import SwiftUI

/// Composition root.
///
/// The only type that knows every layer. It builds the infrastructure adapters,
/// hands them to the feature modules as the domain protocols they expect, and
/// wires the window to the shell. No layout maths, no AppKit configuration, no
/// feature logic — only wiring.
@MainActor
final class AppCoordinator {

    // MARK: Island

    private let metrics: IslandMetrics
    private let detector: ScreenNotchDetector
    private let windowController: NotchWindowController
    private let viewModel: IslandViewModel
    private var statusItem: StatusItemController?

    // MARK: Infrastructure

    private let preferences: UserDefaultsPreferencesStore
    private let notifications: UserNotificationScheduler
    private let calendarProvider: EventKitCalendarProvider
    private var dataStack: IslandDataStack?

    // MARK: Features

    private var todoModule: TodoModule?
    private var calendarModule: CalendarModule?
    private var pomodoroModule: PomodoroModule?
    private var musicModule: MusicModule?

    init(metrics: IslandMetrics = .default) {
        self.metrics = metrics
        self.detector = ScreenNotchDetector(strategy: .preferNotched, metrics: metrics)
        self.windowController = NotchWindowController(detector: detector, metrics: metrics)
        self.preferences = UserDefaultsPreferencesStore()
        self.notifications = UserNotificationScheduler()
        self.calendarProvider = EventKitCalendarProvider()
        self.viewModel = IslandViewModel(
            metrics: metrics,
            theme: .dark,
            selectedModuleID: preferences.selectedModuleID
        )
    }

    func start() {
        registerModules()
        wireIntent()
        wireWindowOutput()

        windowController.setContent(IslandRootView(viewModel: viewModel))
        windowController.start()

        viewModel.geometry = windowController.geometry
        viewModel.state = windowController.state

        statusItem = StatusItemController(
            onToggle: { [weak self] in self?.windowController.toggle() },
            onRedetect: { [weak self] in self?.windowController.refreshGeometry() }
        )

        // Learn the current notification setting without prompting; the prompt
        // comes the first time an alert is genuinely needed.
        Task { [notifications] in
            await notifications.refreshAuthorization()
        }

        if windowController.geometry == nil {
            IslandLog.app.error("Launched without resolvable display geometry")
        }
    }

    func stop() {
        windowController.stop()
        statusItem = nil
    }

    // MARK: Features

    /// Builds the feature modules and registers them in dashboard order.
    ///
    /// Each gets domain protocols, never the concrete adapters, which is what
    /// keeps the feature targets independent of SwiftData, UserNotifications and
    /// EventKit.
    private func registerModules() {
        let stack = openDataStack()

        let todo = TodoModule(
            store: SwiftDataTodoTaskStore(stack: stack),
            preferences: preferences
        )
        let calendar = CalendarModule(
            provider: calendarProvider,
            notifications: notifications
        )
        let pomodoro = PomodoroModule(
            sessionStore: SwiftDataPomodoroSessionStore(stack: stack),
            preferences: preferences,
            notifications: notifications
        )

        let scriptRunner = AppleScriptRunner()
        let music = MusicModule(providers: [
            ScriptingMusicProvider.appleMusic(runner: scriptRunner),
            ScriptingMusicProvider.spotify(runner: scriptRunner)
        ])

        viewModel.modules.register(todo)
        viewModel.modules.register(calendar)
        viewModel.modules.register(pomodoro)
        viewModel.modules.register(music)

        todoModule = todo
        calendarModule = calendar
        pomodoroModule = pomodoro
        musicModule = music
    }

    /// Opens the store on disk, falling back to memory if that fails.
    ///
    /// A corrupt or unreadable store should cost the user their history, not
    /// the whole app: the island still runs, and the failure is logged.
    private func openDataStack() -> IslandDataStack {
        if let stack = dataStack { return stack }

        do {
            let stack = try IslandDataStack()
            dataStack = stack
            return stack
        } catch {
            IslandLog.app.error("Could not open the store on disk, continuing in memory: \(error.localizedDescription, privacy: .public)")
            do {
                let stack = try IslandDataStack(inMemory: true)
                dataStack = stack
                return stack
            } catch {
                // An in-memory container failing means SwiftData itself is
                // unusable, which is not a state the app can paper over.
                fatalError("Could not create an in-memory store: \(error)")
            }
        }
    }

    /// Gives modules a chance to re-read the world when the dashboard opens.
    private func refreshModules() {
        pomodoroModule?.refresh()
        calendarModule?.refresh()
        todoModule?.reload()
        musicModule?.refresh()
    }

    // MARK: Wiring

    /// User intent travelling out of the views and into the window.
    private func wireIntent() {
        viewModel.onToggle = { [weak self] in
            self?.windowController.toggle()
        }
        viewModel.onCollapse = { [weak self] in
            self?.windowController.setState(.compact)
        }
        viewModel.onRedetectDisplay = { [weak self] in
            self?.windowController.refreshGeometry()
        }
        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
        viewModel.onSelectModule = { [weak self] id in
            self?.preferences.selectedModuleID = id
        }
    }

    /// Window state travelling back into the views.
    private func wireWindowOutput() {
        windowController.onStateChange = { [weak self] state in
            guard let self else { return }
            // The island view animates on a change of this value, so a plain
            // assignment is all that is needed here.
            viewModel.state = state
            if state.isExpanded {
                refreshModules()
            }
        }
        windowController.onGeometryChange = { [weak self] geometry in
            self?.viewModel.geometry = geometry
        }
    }
}
