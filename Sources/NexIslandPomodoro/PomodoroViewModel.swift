import Foundation
import NexIslandCore
import Observation

/// Presentation state for the Pomodoro module.
///
/// The state machine itself is `PomodoroEngine` in the domain. What lives here
/// is the three things a pure function cannot do: persist the session, wake up
/// when a phase ends, and record what happened.
///
/// ## Why there is no repeating timer
/// The countdown is derived from the stored end date whenever it is drawn, so
/// nothing has to tick. One `Task` sleeps until the phase is due to end — that
/// is the only scheduled work, and it is cancelled the moment the user pauses.
/// A notification is armed for the same moment, so a finished session is
/// announced even if the app is not on screen.
@MainActor
@Observable
public final class PomodoroViewModel {

    // MARK: State

    public private(set) var session: PomodoroSession
    public private(set) var configuration: PomodoroConfiguration
    public private(set) var todayStats: PomodoroDailyStats = .empty
    public private(set) var errorMessage: String?

    public var isShowingSettings = false

    // MARK: Dependencies

    private let sessionStore: any PomodoroSessionStoring
    private let preferences: any PreferencesStoring
    private let notifications: any IslandNotificationScheduling
    private let clock: () -> Date

    private var wakeTask: Task<Void, Never>?

    private static let notificationIdentifier = IslandNotificationID.pomodoroPhaseComplete

    public init(
        sessionStore: any PomodoroSessionStoring,
        preferences: any PreferencesStoring,
        notifications: any IslandNotificationScheduling,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.sessionStore = sessionStore
        self.preferences = preferences
        self.notifications = notifications
        self.clock = clock
        self.configuration = preferences.pomodoroConfiguration
        self.session = preferences.activePomodoroSession ?? .idleFocus

        reloadStats()
        catchUpAfterRelaunch()
        rearmWakeUp()
    }

    // MARK: Derived

    public func remaining(at now: Date) -> TimeInterval {
        PomodoroEngine.remaining(in: session, at: now, configuration: configuration)
    }

    public func progress(at now: Date) -> Double {
        PomodoroEngine.progress(in: session, at: now, configuration: configuration)
    }

    public var isRunning: Bool { session.runState.isRunning }
    public var isPaused: Bool { session.runState.isPaused }
    public var isIdle: Bool { session.runState.isIdle }

    public var phase: PomodoroPhase { session.phase }

    public var sessionsUntilLongBreak: Int {
        PomodoroEngine.sessionsUntilLongBreak(session, configuration: configuration)
    }

    /// Filled dots for completed focus sessions in the current cycle.
    public var cycleMarkers: [Bool] {
        let interval = max(1, configuration.longBreakInterval)
        let done = session.completedFocusCount % interval
        return (0..<interval).map { $0 < done }
    }

    public var statusLabel: String {
        switch session.runState {
        case .idle: "\(phase.title) · ready"
        case .running: phase.title
        case .paused: "\(phase.title) · paused"
        }
    }

    // MARK: Intent

    public func start() {
        apply(PomodoroEngine.start(session, at: clock(), configuration: configuration))
    }

    public func pause() {
        apply(PomodoroEngine.pause(session, at: clock(), configuration: configuration))
    }

    public func toggleRunning() {
        isRunning ? pause() : start()
    }

    public func reset() {
        apply(PomodoroEngine.reset(session))
    }

    /// Abandons the current interval and moves on.
    public func skip() {
        let advance = PomodoroEngine.skip(session, at: clock(), configuration: configuration)
        record(advance.completed)
        apply(advance.session)
    }

    /// Accepts a finished interval, or ends the current one early as complete.
    public func completeNow() {
        let advance = PomodoroEngine.complete(session, at: clock(), configuration: configuration)
        record(advance.completed)
        apply(advance.session)
    }

    public func setConfiguration(_ newConfiguration: PomodoroConfiguration) {
        configuration = newConfiguration
        preferences.pomodoroConfiguration = newConfiguration

        // A duration change while the clock is stopped should take effect at
        // once; mid-interval it is left alone so the countdown does not jump.
        if session.runState.isIdle {
            persistSession()
        }
        rearmWakeUp()
    }

    public func setFocusMinutes(_ minutes: Int) {
        var updated = configuration
        updated.focusDuration = TimeInterval(minutes * 60)
        setConfiguration(updated)
    }

    public func setShortBreakMinutes(_ minutes: Int) {
        var updated = configuration
        updated.shortBreakDuration = TimeInterval(minutes * 60)
        setConfiguration(updated)
    }

    public func setLongBreakMinutes(_ minutes: Int) {
        var updated = configuration
        updated.longBreakDuration = TimeInterval(minutes * 60)
        setConfiguration(updated)
    }

    public func setLongBreakInterval(_ sessions: Int) {
        var updated = configuration
        updated.longBreakInterval = sessions
        setConfiguration(updated)
    }

    public func setAutoAdvance(_ enabled: Bool) {
        var updated = configuration
        updated.autoAdvance = enabled
        setConfiguration(updated)
    }

    public func dismissError() {
        errorMessage = nil
    }

    /// Re-checks the clock. Called when the island is opened, in case the wake
    /// task was lost — after a long system sleep, for instance.
    public func refresh() {
        if PomodoroEngine.isFinished(session, at: clock()) {
            handlePhaseFinished()
        }
        reloadStats()
    }

    // MARK: Lifecycle plumbing

    /// A phase that ended while the app was closed is still a phase that ended.
    ///
    /// It is recorded at its real end date rather than at launch time, so a
    /// Pomodoro finished last night does not land in today's statistics.
    private func catchUpAfterRelaunch() {
        guard case .running(let endsAt) = session.runState, endsAt <= clock() else { return }

        IslandLog.shell.info("Completing a Pomodoro phase that ended while NexIsland was closed")
        let advance = PomodoroEngine.complete(session, at: endsAt, configuration: configuration)
        record(advance.completed)
        session = advance.session
        persistSession()
        reloadStats()
    }

    private func handlePhaseFinished() {
        guard case .running(let endsAt) = session.runState else { return }
        let advance = PomodoroEngine.complete(session, at: endsAt, configuration: configuration)
        record(advance.completed)
        apply(advance.session, announce: false)
    }

    /// Single point where state changes are stored, re-armed and announced.
    private func apply(_ newSession: PomodoroSession, announce: Bool = true) {
        let wasRunning = session.runState.isRunning
        session = newSession
        persistSession()
        rearmWakeUp()

        if announce, !wasRunning, newSession.runState.isRunning {
            armCompletionNotification()
        } else if !newSession.runState.isRunning {
            notifications.cancel(id: Self.notificationIdentifier)
        }
    }

    private func persistSession() {
        // An untouched, idle focus session is the default state; storing it
        // would just mean writing on every launch.
        if session == .idleFocus {
            preferences.activePomodoroSession = nil
        } else {
            preferences.activePomodoroSession = session
        }
    }

    private func rearmWakeUp() {
        wakeTask?.cancel()
        wakeTask = nil

        guard let fireDate = PomodoroEngine.wakeUpDate(for: session) else { return }
        let delay = fireDate.timeIntervalSince(clock())

        wakeTask = Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard let self, !Task.isCancelled else { return }
            self.handlePhaseFinished()
        }
    }

    private func armCompletionNotification() {
        guard case .running(let endsAt) = session.runState else { return }

        let request = IslandNotificationRequest(
            id: Self.notificationIdentifier,
            title: session.phase == .focus ? "Focus session complete" : "Break over",
            body: session.phase == .focus
                ? "Time for a break."
                : "Back to it — \(configuration.duration(of: .focus).minuteLabel) of focus next.",
            fireDate: endsAt
        )

        notifications.schedule(request)
    }

    private func record(_ completed: CompletedPomodoroSession?) {
        guard let completed else { return }
        do {
            try sessionStore.record(completed)
            reloadStats()
        } catch {
            IslandLog.shell.error("Could not record a Pomodoro session: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Could not save that session"
        }
    }

    private func reloadStats() {
        do {
            todayStats = PomodoroDailyStats.summarize(
                try sessionStore.sessions(onDayOf: clock())
            )
        } catch {
            IslandLog.shell.error("Could not load today's focus statistics: \(error.localizedDescription, privacy: .public)")
            todayStats = .empty
        }
    }
}

extension TimeInterval {

    /// `25:00` — the countdown format.
    var countdownLabel: String {
        let total = Int(rounded(.up))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }

    /// `25 min`, `1 h 05 m` — for prose.
    var minuteLabel: String {
        let total = Int(rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return minutes == 0 ? "\(hours) h" : String(format: "%d h %02d m", hours, minutes)
        }
        return "\(max(minutes, 0)) min"
    }
}
