import Foundation

/// Which kind of interval is on the clock.
public enum PomodoroPhase: String, CaseIterable, Codable, Sendable {
    case focus
    case shortBreak
    case longBreak

    public var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short Break"
        case .longBreak: "Long Break"
        }
    }

    public var isBreak: Bool { self != .focus }

    public var systemImage: String {
        switch self {
        case .focus: "brain.head.profile"
        case .shortBreak: "cup.and.saucer"
        case .longBreak: "figure.walk"
        }
    }
}

/// Whether the clock is running, and until when.
///
/// `running` stores the **end date**, not a remaining duration. That is the
/// whole reliability story for this timer: the countdown is recomputed from the
/// wall clock on every read, so it stays correct while the island is collapsed,
/// across app relaunches, and across the Mac going to sleep — none of which a
/// decrementing counter survives.
public enum PomodoroRunState: Equatable, Codable, Sendable {
    case idle
    case running(endsAt: Date)
    case paused(remaining: TimeInterval)

    public var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    public var isPaused: Bool {
        if case .paused = self { return true }
        return false
    }

    public var isIdle: Bool {
        if case .idle = self { return true }
        return false
    }
}

/// The live state of the Pomodoro timer. Small, `Codable` and `Sendable`, so it
/// round-trips through preferences and survives a relaunch untouched.
public struct PomodoroSession: Equatable, Codable, Sendable {

    public var phase: PomodoroPhase
    public var runState: PomodoroRunState

    /// Focus sessions completed since the last long break. Drives when the long
    /// break is offered.
    public var completedFocusCount: Int

    /// When the current phase was first started, so a finished interval can be
    /// recorded with a real start date rather than an inferred one.
    public var startedAt: Date?

    public init(
        phase: PomodoroPhase = .focus,
        runState: PomodoroRunState = .idle,
        completedFocusCount: Int = 0,
        startedAt: Date? = nil
    ) {
        self.phase = phase
        self.runState = runState
        self.completedFocusCount = completedFocusCount
        self.startedAt = startedAt
    }

    public static let idleFocus = PomodoroSession()
}

/// A finished interval, as recorded for statistics.
public struct CompletedPomodoroSession: Identifiable, Equatable, Codable, Sendable {

    public let id: UUID
    public let phase: PomodoroPhase
    public let startedAt: Date
    public let endedAt: Date

    /// How long the interval was meant to run, which can exceed `endedAt -
    /// startedAt` when the user skipped, or fall short when they paused.
    public let plannedDuration: TimeInterval

    /// `false` when the interval was skipped rather than run to the end.
    public let ranToCompletion: Bool

    public init(
        id: UUID = UUID(),
        phase: PomodoroPhase,
        startedAt: Date,
        endedAt: Date,
        plannedDuration: TimeInterval,
        ranToCompletion: Bool
    ) {
        self.id = id
        self.phase = phase
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedDuration = plannedDuration
        self.ranToCompletion = ranToCompletion
    }

    public var actualDuration: TimeInterval { max(0, endedAt.timeIntervalSince(startedAt)) }
}

/// Aggregated focus for one day.
public struct PomodoroDailyStats: Equatable, Sendable {

    public let focusSessions: Int
    public let focusTime: TimeInterval
    public let breakTime: TimeInterval

    public init(focusSessions: Int, focusTime: TimeInterval, breakTime: TimeInterval) {
        self.focusSessions = focusSessions
        self.focusTime = focusTime
        self.breakTime = breakTime
    }

    public static let empty = PomodoroDailyStats(focusSessions: 0, focusTime: 0, breakTime: 0)

    /// Only completed focus intervals count towards the session tally; a skipped
    /// interval contributes its elapsed time but not a tally mark.
    public static func summarize(_ sessions: [CompletedPomodoroSession]) -> PomodoroDailyStats {
        var focusSessions = 0
        var focusTime: TimeInterval = 0
        var breakTime: TimeInterval = 0

        for session in sessions {
            if session.phase == .focus {
                focusTime += session.actualDuration
                if session.ranToCompletion { focusSessions += 1 }
            } else {
                breakTime += session.actualDuration
            }
        }

        return PomodoroDailyStats(
            focusSessions: focusSessions,
            focusTime: focusTime,
            breakTime: breakTime
        )
    }
}
