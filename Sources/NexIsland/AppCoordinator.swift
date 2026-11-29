import AppKit
import NexIslandCalendar
import NexIslandClipboard
import NexIslandCore
import NexIslandInsights
import NexIslandMusic
import NexIslandMusicBridge
import NexIslandNotch
import NexIslandNotes
import NexIslandNotifications
import NexIslandPersistence
import NexIslandPomodoro
import NexIslandSettings
import NexIslandShell
import NexIslandSystem
import NexIslandSystemMonitor
import NexIslandTodo
import NexIslandWeather
import NexIslandWeatherService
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
    private let systemNotifications: UserNotificationScheduler
    /// What features get: the system scheduler behind the user's alert settings.
    private let notifications: GatedNotificationScheduler
    private let launchAtLogin = SMAppServiceLaunchAtLogin()
    private let hotKey = CarbonHotKeyRegistrar()
    private var settingsWindow: SettingsWindowController?
    private let calendarProvider: EventKitCalendarProvider
    private var dataStack: IslandDataStack?

    // MARK: Features

    private var todoModule: TodoModule?
    private var calendarModule: CalendarModule?
    private var pomodoroModule: PomodoroModule?
    private var musicModule: MusicModule?
    private var insightsModule: InsightsModule?
    private var notesModule: NotesModule?
    private var weatherModule: WeatherModule?

    init(metrics: IslandMetrics = .default) {
        self.metrics = metrics
        self.detector = ScreenNotchDetector(strategy: .preferNotched, metrics: metrics)
        self.windowController = NotchWindowController(detector: detector, metrics: metrics)
        let preferences = UserDefaultsPreferencesStore()
        let systemNotifications = UserNotificationScheduler()
        self.preferences = preferences
        self.systemNotifications = systemNotifications
        self.notifications = GatedNotificationScheduler(base: systemNotifications) { id in
            preferences.islandSettings.allowsNotification(id: id)
        }
        self.calendarProvider = EventKitCalendarProvider()
        self.viewModel = IslandViewModel(
            metrics: metrics,
            theme: preferences.islandSettings.theme,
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
            onRedetect: { [weak self] in self?.windowController.refreshGeometry() },
            onSettings: { [weak self] in self?.openSettings() }
        )

        apply(preferences.islandSettings)

        let options = LaunchOptions()
        if let tab = options.tab { viewModel.selectedModuleID = tab }
        if options.startsExpanded { windowController.setState(.expanded, animated: false) }

        // Learn the current notification setting without prompting; the prompt
        // comes the first time an alert is genuinely needed.
        Task { [systemNotifications] in
            await systemNotifications.refreshAuthorization()
        }

        if windowController.geometry == nil {
            IslandLog.app.error("Launched without resolvable display geometry")
        }
    }

    func stop() {
        notesModule?.flush()
        hotKey.unregister()
        windowController.stop()
        statusItem = nil
    }

    // MARK: Settings

    /// Applies a settings value to every layer. Returns whether the global
    /// shortcut registered, so the settings window can say when it did not.
    @discardableResult
    private func apply(_ settings: IslandSettings) -> Bool {
        viewModel.theme = settings.theme
        viewModel.moduleOrder = settings.moduleOrder
        viewModel.hiddenModuleIDs = settings.hiddenModules
        windowController.opensOnHover = settings.openOnHover

        calendarModule?.setReminderLeadMinutes(settings.reminderLeadMinutes)
        if !settings.pomodoroAlerts {
            systemNotifications.cancel(id: IslandNotificationID.pomodoroPhaseComplete)
        }
        if !settings.calendarReminders {
            systemNotifications.cancel(id: IslandNotificationID.calendarNextEvent)
        }

        return hotKey.register(settings.hotKey) { [weak self] in
            self?.windowController.toggle()
        }
    }

    private func openSettings() {
        windowController.setState(.compact)

        if settingsWindow == nil {
            let descriptors = viewModel.modules.modules.map {
                ModuleDescriptor(id: $0.id, title: $0.title, systemImage: $0.systemImage)
            }
            let settingsViewModel = SettingsViewModel(
                modules: descriptors,
                preferences: preferences,
                launchController: launchAtLogin
            ) { [weak self] settings in
                self?.apply(settings) ?? true
            }
            settingsWindow = SettingsWindowController {
                AnyView(
                    SettingsView(viewModel: settingsViewModel) {
                        SMAppServiceLaunchAtLogin.openLoginItemsSettings()
                    }
                )
            }
        }
        settingsWindow?.show()
    }

    // MARK: Features

    /// Builds the feature modules and registers them in dashboard order.
    ///
    /// Each gets domain protocols, never the concrete adapters, which is what
    /// keeps the feature targets independent of SwiftData, UserNotifications and
    /// EventKit.
    private func registerModules() {
        let stack = openDataStack()

        let taskStore = SwiftDataTodoTaskStore(stack: stack)
        let sessionStore = SwiftDataPomodoroSessionStore(stack: stack)

        let todo = TodoModule(
            store: taskStore,
            preferences: preferences
        )
        let calendar = CalendarModule(
            provider: calendarProvider,
            notifications: notifications
        )
        let pomodoro = PomodoroModule(
            sessionStore: sessionStore,
            preferences: preferences,
            notifications: notifications
        )

        let scriptRunner = AppleScriptRunner()
        let music = MusicModule(providers: [
            ScriptingMusicProvider.appleMusic(runner: scriptRunner),
            ScriptingMusicProvider.spotify(runner: scriptRunner)
        ])

        let insights = InsightsModule(tasks: taskStore, sessions: sessionStore, calendarProvider: calendarProvider)
        let notes = NotesModule(store: SwiftDataNoteStore(stack: stack))
        let weather = WeatherModule(provider: OpenMeteoWeatherProvider(), preferences: preferences)
        let system = SystemMonitorModule(sampler: MachSystemMetricsSampler())
        let clipboard = ClipboardModule(pasteboard: SystemPasteboard(), preferences: preferences)

        // Dashboard order. "Today" leads: the plan's promise is everything
        // important at a glance, and that is the glance.
        for module: any IslandModule in [insights, todo, calendar, pomodoro, music, notes, weather, system, clipboard] {
            viewModel.modules.register(module)
        }

        todoModule = todo
        calendarModule = calendar
        pomodoroModule = pomodoro
        musicModule = music
        insightsModule = insights
        notesModule = notes
        weatherModule = weather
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
        insightsModule?.refresh()
        weatherModule?.refresh()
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
        viewModel.onOpenSettings = { [weak self] in
            self?.openSettings()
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
            } else {
                notesModule?.flush()
            }
        }
        windowController.onGeometryChange = { [weak self] geometry in
            self?.viewModel.geometry = geometry
        }
    }
}
