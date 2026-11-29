import Foundation

/// The Pomodoro state machine.
///
/// Every operation is a pure function of `(session, now, configuration)`, which
/// is what makes a timer testable: a whole 4-session cycle can be driven through
/// in a unit test with no clock, no sleeping and no flakiness.
///
/// The engine never schedules anything. Deciding *when* to wake up, recording
/// finished intervals and firing notifications belong to the view model.
public enum PomodoroEngine {

    /// What happened when a session was advanced.
    public struct Advance: Equatable, Sendable {
        public let session: PomodoroSession
        /// The interval that just ended, when there was one to record.
        public let completed: CompletedPomodoroSession?

        public init(session: PomodoroSession, completed: CompletedPomodoroSession?) {
            self.session = session
            self.completed = completed
        }
    }

    // MARK: Reading the clock

    /// Seconds left in the current phase. Never negative.
    public static func remaining(
        in session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> TimeInterval {
        switch session.runState {
        case .idle:
            return configuration.duration(of: session.phase)
        case .running(let endsAt):
            return max(0, endsAt.timeIntervalSince(now))
        case .paused(let remaining):
            return max(0, remaining)
        }
    }

    /// Elapsed fraction of the current phase, `0...1`.
    public static func progress(
        in session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> Double {
        let total = configuration.duration(of: session.phase)
        guard total > 0 else { return 0 }
        let left = remaining(in: session, at: now, configuration: configuration)
        return min(1, max(0, (total - left) / total))
    }

    /// Whether a running phase has reached its end.
    public static func isFinished(_ session: PomodoroSession, at now: Date) -> Bool {
        guard case .running(let endsAt) = session.runState else { return false }
        return now >= endsAt
    }

    /// When the timer next needs attention, or `nil` while idle or paused.
    public static func wakeUpDate(for session: PomodoroSession) -> Date? {
        guard case .running(let endsAt) = session.runState else { return nil }
        return endsAt
    }

    // MARK: Transitions

    /// Starts an idle phase, or resumes a paused one.
    public static func start(
        _ session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> PomodoroSession {
        var updated = session

        switch session.runState {
        case .running:
            return session
        case .idle:
            updated.startedAt = now
            updated.runState = .running(endsAt: now.addingTimeInterval(configuration.duration(of: session.phase)))
        case .paused(let remaining):
            // Keep the original start date: the interval is the same one.
            updated.startedAt = session.startedAt ?? now
            updated.runState = .running(endsAt: now.addingTimeInterval(max(0, remaining)))
        }

        return updated
    }

    public static func resume(
        _ session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> PomodoroSession {
        start(session, at: now, configuration: configuration)
    }

    /// Freezes the countdown, keeping the seconds that were left.
    public static func pause(
        _ session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> PomodoroSession {
        guard case .running = session.runState else { return session }
        var updated = session
        updated.runState = .paused(
            remaining: remaining(in: session, at: now, configuration: configuration)
        )
        return updated
    }

    /// Returns the current phase to its full duration, idle. The cycle position
    /// is kept: resetting one interval should not lose three completed ones.
    public static func reset(_ session: PomodoroSession) -> PomodoroSession {
        var updated = session
        updated.runState = .idle
        updated.startedAt = nil
        return updated
    }

    /// Abandons the current interval and moves to the next phase.
    ///
    /// A skipped focus interval does **not** count towards the cycle or the
    /// daily tally — it is still recorded, marked as not having run to
    /// completion, because time spent is worth seeing even when the session was
    /// cut short.
    public static func skip(
        _ session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> Advance {
        let record = completedRecord(
            for: session,
            endedAt: now,
            configuration: configuration,
            ranToCompletion: false
        )

        var updated = session
        updated.phase = nextPhase(
            after: session.phase,
            completedFocusCount: session.completedFocusCount,
            configuration: configuration
        )
        updated.runState = .idle
        updated.startedAt = nil

        return Advance(session: updated, completed: record)
    }

    /// Completes the current interval and moves to the next phase.
    ///
    /// Called when `isFinished` is true, or by the user accepting a finished
    /// phase. A completed focus interval increments the cycle counter *before*
    /// the next phase is chosen, so the fourth focus session leads into the long
    /// break rather than the fifth.
    public static func complete(
        _ session: PomodoroSession,
        at now: Date,
        configuration: PomodoroConfiguration
    ) -> Advance {
        let record = completedRecord(
            for: session,
            endedAt: now,
            configuration: configuration,
            ranToCompletion: true
        )

        var updated = session
        if session.phase == .focus {
            updated.completedFocusCount = session.completedFocusCount + 1
        }

        updated.phase = nextPhase(
            after: session.phase,
            completedFocusCount: updated.completedFocusCount,
            configuration: configuration
        )
        updated.startedAt = nil
        updated.runState = .idle

        if configuration.autoAdvance {
            updated = start(updated, at: now, configuration: configuration)
        }

        // Finishing the long break closes the cycle and starts counting again.
        if session.phase == .longBreak {
            updated.completedFocusCount = 0
        }

        return Advance(session: updated, completed: record)
    }

    /// Which phase follows this one.
    public static func nextPhase(
        after phase: PomodoroPhase,
        completedFocusCount: Int,
        configuration: PomodoroConfiguration
    ) -> PomodoroPhase {
        switch phase {
        case .focus:
            let interval = max(1, configuration.longBreakInterval)
            return completedFocusCount > 0 && completedFocusCount % interval == 0
                ? .longBreak
                : .shortBreak
        case .shortBreak, .longBreak:
            return .focus
        }
    }

    /// Focus sessions still to go before the next long break.
    public static func sessionsUntilLongBreak(
        _ session: PomodoroSession,
        configuration: PomodoroConfiguration
    ) -> Int {
        let interval = max(1, configuration.longBreakInterval)
        let done = session.completedFocusCount % interval
        return interval - done
    }

    // MARK: Helpers

    private static func completedRecord(
        for session: PomodoroSession,
        endedAt: Date,
        configuration: PomodoroConfiguration,
        ranToCompletion: Bool
    ) -> CompletedPomodoroSession? {
        // Nothing to record for a phase that was never started.
        guard let startedAt = session.startedAt, !session.runState.isIdle else { return nil }

        return CompletedPomodoroSession(
            phase: session.phase,
            startedAt: startedAt,
            endedAt: max(startedAt, endedAt),
            plannedDuration: configuration.duration(of: session.phase),
            ranToCompletion: ranToCompletion
        )
    }
}
