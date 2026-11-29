import Foundation

/// Focus on one calendar day.
public struct DayFocus: Identifiable, Equatable, Sendable {
    public let date: Date
    public let focusTime: TimeInterval
    public let sessions: Int
    public var id: Date { date }

    public init(date: Date, focusTime: TimeInterval, sessions: Int) {
        self.date = date; self.focusTime = focusTime; self.sessions = sessions
    }
}

/// A week of focus.
public struct FocusWeek: Equatable, Sendable {
    public let days: [DayFocus]
    /// Consecutive days, ending today or yesterday, with a completed session.
    public let streak: Int

    public var totalFocus: TimeInterval { days.reduce(0) { $0 + $1.focusTime } }
    public var totalSessions: Int { days.reduce(0) { $0 + $1.sessions } }
    public var best: DayFocus? { days.filter { $0.focusTime > 0 }.max { $0.focusTime < $1.focusTime } }

    /// Average over the days *before* today, so a half-finished today does not
    /// drag its own comparison down.
    public var priorAverage: TimeInterval {
        let prior = days.dropLast()
        guard !prior.isEmpty else { return 0 }
        return prior.reduce(0) { $0 + $1.focusTime } / Double(prior.count)
    }
}

public enum FocusStatistics {

    /// The seven days ending on `today`, oldest first, with empty days present
    /// rather than missing — a chart with gaps closed up lies about the week.
    public static func week(
        from sessions: [CompletedPomodoroSession],
        endingOn today: Date,
        calendar: Calendar = .current
    ) -> FocusWeek {
        let todayStart = calendar.startOfDay(for: today)
        let days: [DayFocus] = (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { return nil }
            let onDay = sessions.filter { $0.phase == .focus && calendar.isDate($0.endedAt, inSameDayAs: day) }
            return DayFocus(
                date: day,
                focusTime: onDay.reduce(0) { $0 + $1.actualDuration },
                sessions: onDay.filter(\.ranToCompletion).count
            )
        }
        return FocusWeek(days: days, streak: streak(from: sessions, today: today, calendar: calendar))
    }

    /// A streak is not broken by today simply not having started yet.
    public static func streak(
        from sessions: [CompletedPomodoroSession],
        today: Date,
        calendar: Calendar = .current
    ) -> Int {
        let activeDays = Set(
            sessions
                .filter { $0.phase == .focus && $0.ranToCompletion }
                .map { calendar.startOfDay(for: $0.endedAt) }
        )

        var cursor = calendar.startOfDay(for: today)
        if !activeDays.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
                  activeDays.contains(yesterday) else { return 0 }
            cursor = yesterday
        }

        var count = 0
        while activeDays.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }
}

/// One glance at the day, assembled from every feature's data through their
/// ports — never from the features themselves.
public struct DailySummary: Equatable, Sendable {
    public var tasksCompleted: Int
    public var tasksOpen: Int
    public var tasksOverdue: Int
    public var focusSessions: Int
    public var focusTime: TimeInterval
    public var eventsTotal: Int?
    public var eventsRemaining: Int?
    public var nextEvent: CalendarEvent?

    public static func make(
        tasks: [TodoTask],
        sessions: [CompletedPomodoroSession],
        events: [CalendarEvent]?,
        now: Date,
        calendar: Calendar = .current
    ) -> DailySummary {
        let progress = TodoQuery.todayProgress(tasks, on: now, calendar: calendar)
        let today = PomodoroDailyStats.summarize(sessions.filter { calendar.isDate($0.endedAt, inSameDayAs: now) })
        let todaysEvents = events.map { CalendarAgenda.events($0, onDayOf: now, calendar: calendar) }

        return DailySummary(
            tasksCompleted: progress.completed,
            tasksOpen: progress.open,
            tasksOverdue: tasks.filter { $0.isOverdue(at: now) }.count,
            focusSessions: today.focusSessions,
            focusTime: today.focusTime,
            eventsTotal: todaysEvents?.count,
            eventsRemaining: todaysEvents?.filter { !$0.hasEnded(at: now) }.count,
            nextEvent: events.flatMap { CalendarAgenda.nextEvent(in: $0, at: now) }
        )
    }

    /// One sentence, for the top of the summary.
    public var headline: String {
        var parts: [String] = []
        if tasksCompleted > 0 { parts.append("\(tasksCompleted) task\(tasksCompleted == 1 ? "" : "s") done") }
        if focusSessions > 0 { parts.append("\(focusSessions) focus session\(focusSessions == 1 ? "" : "s")") }
        if let remaining = eventsRemaining, remaining > 0 {
            parts.append("\(remaining) event\(remaining == 1 ? "" : "s") to go")
        }
        if parts.isEmpty { return tasksOpen > 0 ? "\(tasksOpen) task\(tasksOpen == 1 ? "" : "s") on today's list" : "A clear day so far" }
        return parts.joined(separator: " · ")
    }
}
