import Foundation
import NexIslandCore
import Observation

/// Daily Summary and Focus Statistics.
///
/// Reads tasks, sessions and events through their ports — the same stores the
/// Tasks, Focus and Calendar modules use — and depends on none of those
/// modules. Aggregation without coupling.
@MainActor
@Observable
public final class InsightsViewModel {

    public private(set) var summary: DailySummary?
    public private(set) var week: FocusWeek?
    public private(set) var calendarConnected = false
    public private(set) var errorMessage: String?

    private let tasks: any TodoTaskStoring
    private let sessions: any PomodoroSessionStoring
    private let calendarProvider: any CalendarEventProviding
    private let calendar: Calendar
    private let clock: () -> Date

    public init(
        tasks: any TodoTaskStoring,
        sessions: any PomodoroSessionStoring,
        calendarProvider: any CalendarEventProviding,
        calendar: Calendar = .current,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.tasks = tasks
        self.sessions = sessions
        self.calendarProvider = calendarProvider
        self.calendar = calendar
        self.clock = clock
        refresh()
    }

    public func refresh() {
        let now = clock()
        do {
            let allTasks = try tasks.loadTasks()
            let weekStart = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)) ?? now
            let recent = try sessions.sessions(from: weekStart.addingTimeInterval(-7 * 86_400), to: now.addingTimeInterval(1))

            var events: [CalendarEvent]?
            calendarConnected = calendarProvider.isAvailable && calendarProvider.access.canRead
            if calendarConnected, let day = calendar.dateInterval(of: .day, for: now) {
                events = try? calendarProvider.events(from: day.start, to: day.end.addingTimeInterval(86_400))
            }

            summary = DailySummary.make(tasks: allTasks, sessions: recent, events: events, now: now, calendar: calendar)
            week = FocusStatistics.week(from: recent, endingOn: now, calendar: calendar)
            errorMessage = nil
        } catch {
            errorMessage = "Could not read today's data"
        }
    }

    public func weekdayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("EEEEE")
        return formatter.string(from: date)
    }

    public func isToday(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: clock()) }

    public var greeting: String {
        switch calendar.component(.hour, from: clock()) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Working late"
        }
    }

    public static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(minutes)m" }
        return minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
    }
}
