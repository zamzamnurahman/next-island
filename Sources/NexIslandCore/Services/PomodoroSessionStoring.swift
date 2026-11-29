import Foundation

/// Persistence port for finished Pomodoro intervals.
@MainActor
public protocol PomodoroSessionStoring: AnyObject {
    func record(_ session: CompletedPomodoroSession) throws

    /// Intervals that ended on the same calendar day as `date`.
    func sessions(onDayOf date: Date) throws -> [CompletedPomodoroSession]

    /// Intervals that ended within the given range, oldest first.
    func sessions(from start: Date, to end: Date) throws -> [CompletedPomodoroSession]
}
