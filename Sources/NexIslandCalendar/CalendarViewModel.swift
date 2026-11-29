import Foundation
import NexIslandCore
import Observation

/// Presentation state for the Calendar module.
///
/// One EventKit query covers everything on screen — today, the next fortnight
/// and the visible month — and `CalendarAgenda` in the domain derives the three
/// lists from it. Querying once keeps the module cheap enough to refresh on
/// every calendar change notification.
@MainActor
@Observable
public final class CalendarViewModel {

    public enum Mode: String, CaseIterable, Sendable {
        case agenda
        case month

        public var title: String {
            switch self {
            case .agenda: "Agenda"
            case .month: "Month"
            }
        }

        public var systemImage: String {
            switch self {
            case .agenda: "list.bullet"
            case .month: "calendar"
            }
        }
    }

    // MARK: State

    public private(set) var access: CalendarAccess
    public private(set) var events: [CalendarEvent] = []
    public private(set) var errorMessage: String?
    public private(set) var isRequestingAccess = false

    public var mode: Mode = .agenda
    public var visibleMonth: Date
    public var selectedDate: Date

    /// Quick event composer.
    public var isComposing = false
    public var draftTitle: String = ""
    public var draftStart: Date
    public var draftDurationMinutes: Int = 30

    /// How long before an event its reminder fires.
    public var reminderLeadMinutes: Int = 5

    // MARK: Dependencies

    private let provider: any CalendarEventProviding
    private let notifications: any IslandNotificationScheduling
    private let calendar: Calendar
    private let clock: () -> Date

    private static let reminderIdentifier = IslandNotificationID.calendarNextEvent

    public init(
        provider: any CalendarEventProviding,
        notifications: any IslandNotificationScheduling,
        calendar: Calendar = .current,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.provider = provider
        self.notifications = notifications
        self.calendar = calendar
        self.clock = clock

        let now = clock()
        self.access = provider.access
        self.visibleMonth = now
        self.selectedDate = now
        self.draftStart = Self.nextHalfHour(after: now, calendar: calendar)

        provider.observeChanges { [weak self] in
            self?.refresh()
        }

        refresh()
    }

    public var isAvailable: Bool { provider.isAvailable }

    // MARK: Derived

    public var todayEvents: [CalendarEvent] {
        CalendarAgenda.events(events, onDayOf: clock(), calendar: calendar)
    }

    public var upcomingEvents: [CalendarEvent] {
        CalendarAgenda.upcoming(
            events,
            after: clock(),
            excludingDayOf: clock(),
            limit: 4,
            calendar: calendar
        )
    }

    public var selectedDayEvents: [CalendarEvent] {
        CalendarAgenda.events(events, onDayOf: selectedDate, calendar: calendar)
    }

    public var nextEvent: CalendarEvent? {
        CalendarAgenda.nextEvent(in: events, at: clock())
    }

    public var daysWithEvents: Set<Int> {
        CalendarAgenda.daysWithEvents(in: events, monthOf: visibleMonth, calendar: calendar)
    }

    /// Seconds until the next event starts; negative while it is in progress.
    public func timeUntilNextEvent(at now: Date) -> TimeInterval? {
        guard let nextEvent else { return nil }
        return CalendarAgenda.timeUntilStart(of: nextEvent, at: now)
    }

    public var canCreateEvents: Bool { access.canCreateEvents }

    // MARK: Loading

    public func refresh() {
        access = provider.access

        guard provider.isAvailable else {
            events = []
            return
        }
        guard access.canRead else {
            events = []
            return
        }

        let now = clock()
        let range = fetchRange(now: now)

        do {
            events = try provider.events(from: range.start, to: range.end)
            errorMessage = nil
            scheduleNextEventReminder()
        } catch {
            events = []
            report(error, context: "Could not read your calendar")
        }
    }

    public func requestAccess() async {
        guard provider.isAvailable, !isRequestingAccess else { return }
        isRequestingAccess = true
        access = await provider.requestAccess()
        isRequestingAccess = false
        refresh()
    }

    /// Covers today, the next three weeks, and the whole visible month, so the
    /// agenda, the countdown and the month grid all come from one query.
    private func fetchRange(now: Date) -> (start: Date, end: Date) {
        let today = calendar.dateInterval(of: .day, for: now)
        let month = calendar.dateInterval(of: .month, for: visibleMonth)

        let start = min(today?.start ?? now, month?.start ?? now)
        let defaultEnd = calendar.date(byAdding: .day, value: 21, to: now) ?? now
        let end = max(defaultEnd, month?.end ?? defaultEnd)

        return (start, end)
    }

    // MARK: Month navigation

    public func showMonth(offsetBy months: Int) {
        guard let moved = calendar.date(byAdding: .month, value: months, to: visibleMonth) else { return }
        visibleMonth = moved
        refresh()
    }

    public func showCurrentMonth() {
        visibleMonth = clock()
        selectedDate = clock()
        refresh()
    }

    public func select(day: Date) {
        selectedDate = day
    }

    // MARK: Quick event creation

    public func beginComposing() {
        draftStart = Self.nextHalfHour(after: clock(), calendar: calendar)
        draftTitle = ""
        isComposing = true
    }

    public func cancelComposing() {
        isComposing = false
        draftTitle = ""
    }

    public func createDraftEvent() {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        let end = draftStart.addingTimeInterval(TimeInterval(max(5, draftDurationMinutes) * 60))

        do {
            try provider.createEvent(
                title: title,
                startDate: draftStart,
                endDate: end,
                isAllDay: false
            )
            isComposing = false
            draftTitle = ""
            refresh()
        } catch {
            report(error, context: "Could not create the event")
        }
    }

    public func dismissError() {
        errorMessage = nil
    }

    // MARK: Reminders

    /// Arms a single reminder for the next event, replacing any previous one.
    ///
    /// Deliberately one reminder rather than one per event: the island is a
    /// companion, not a second notification system, and the system Calendar
    /// already owns per-event alerts.
    private func scheduleNextEventReminder() {
        guard let nextEvent, reminderLeadMinutes > 0 else {
            notifications.cancel(id: Self.reminderIdentifier)
            return
        }

        let fireDate = nextEvent.startDate
            .addingTimeInterval(-TimeInterval(reminderLeadMinutes * 60))

        guard fireDate > clock() else {
            notifications.cancel(id: Self.reminderIdentifier)
            return
        }

        let request = IslandNotificationRequest(
            id: Self.reminderIdentifier,
            title: nextEvent.title,
            body: "Starts in \(reminderLeadMinutes) minutes.",
            fireDate: fireDate
        )

        notifications.schedule(request)
    }

    // MARK: Helpers

    private func report(_ error: Error, context: String) {
        IslandLog.shell.error("\(context, privacy: .public): \(error.localizedDescription, privacy: .public)")
        errorMessage = (error as? LocalizedError)?.errorDescription ?? context
    }

    /// Rounds up to the next :00 or :30 — the start time a person most often
    /// means when they add an event in a hurry.
    private static func nextHalfHour(after date: Date, calendar: Calendar) -> Date {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        guard let minute = components.minute else { return date }
        let addition = minute < 30 ? 30 - minute : 60 - minute
        return calendar.date(byAdding: .minute, value: addition, to: date)
            .map { calendar.date(bySetting: .second, value: 0, of: $0) ?? $0 }
            ?? date
    }

    // MARK: Formatting

    public func dayLabel(for date: Date) -> String {
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return formatter.string(from: date)
    }

    public func monthLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter.string(from: date)
    }

    public func timeLabel(for event: CalendarEvent) -> String {
        guard !event.isAllDay else { return "All day" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: event.startDate)
    }

    /// "in 12 min", "in 3 h 20 m", "now".
    public func countdownLabel(seconds: TimeInterval) -> String {
        if seconds <= 0 { return "now" }

        let totalMinutes = Int(seconds / 60)
        if totalMinutes < 1 { return "in under a minute" }
        if totalMinutes < 60 { return "in \(totalMinutes) min" }

        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours < 24 {
            return minutes == 0 ? "in \(hours) h" : "in \(hours) h \(minutes) m"
        }

        let days = hours / 24
        return days == 1 ? "tomorrow" : "in \(days) days"
    }

    /// Localised weekday initials, starting on the user's first weekday.
    public var weekdaySymbols: [String] {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        let symbols = formatter.veryShortStandaloneWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    /// Day cells for the visible month, padded so the first of the month lands
    /// under the right weekday. `nil` marks a padding cell.
    public var monthGridDays: [Date?] {
        guard
            let monthInterval = calendar.dateInterval(of: .month, for: visibleMonth),
            let dayCount = calendar.range(of: .day, in: .month, for: visibleMonth)?.count
        else { return [] }

        let firstWeekday = calendar.component(.weekday, from: monthInterval.start)
        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for offset in 0..<dayCount {
            cells.append(calendar.date(byAdding: .day, value: offset, to: monthInterval.start))
        }
        // Pad to whole weeks so the grid does not reflow between months.
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }

    public func isToday(_ date: Date) -> Bool { calendar.isDateInToday(date) }

    public func isSelected(_ date: Date) -> Bool {
        calendar.isDate(date, inSameDayAs: selectedDate)
    }

    public func dayNumber(of date: Date) -> Int { calendar.component(.day, from: date) }
}
