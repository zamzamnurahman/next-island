import Foundation

/// A calendar event, flattened out of EventKit.
///
/// The Calendar feature works on these rather than on `EKEvent`, so its agenda
/// grouping and countdown rules can be tested without the user's real calendar
/// and without a permission prompt.
public struct CalendarEvent: Identifiable, Equatable, Hashable, Sendable {

    public let id: String
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var isAllDay: Bool
    public var location: String?
    public var calendarTitle: String
    /// Colour of the owning calendar, as RGBA components in `0...1`.
    public var calendarColor: ColorComponents?
    public var notes: String?
    public var url: URL?

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        location: String? = nil,
        calendarTitle: String = "",
        calendarColor: ColorComponents? = nil,
        notes: String? = nil,
        url: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.location = location
        self.calendarTitle = calendarTitle
        self.calendarColor = calendarColor
        self.notes = notes
        self.url = url
    }

    /// Calendar colour without dragging SwiftUI or AppKit into the domain.
    public struct ColorComponents: Equatable, Hashable, Sendable {
        public let red: Double
        public let green: Double
        public let blue: Double
        public let alpha: Double

        public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }
    }

    public var duration: TimeInterval { max(0, endDate.timeIntervalSince(startDate)) }

    public func isInProgress(at now: Date) -> Bool {
        startDate <= now && now < endDate
    }

    public func hasEnded(at now: Date) -> Bool { endDate <= now }

    public func occurs(onDayOf date: Date, calendar: Calendar = .current) -> Bool {
        guard let dayStart = calendar.dateInterval(of: .day, for: date) else {
            return calendar.isDate(startDate, inSameDayAs: date)
        }
        // An event counts as occurring on a day if it overlaps that day at all,
        // so a meeting running past midnight shows on both days.
        return startDate < dayStart.end && endDate > dayStart.start
    }
}

/// Whether the app may read, and write, the user's calendar.
public enum CalendarAccess: Equatable, Sendable {
    case notDetermined
    case denied
    case restricted
    case writeOnly
    case fullAccess
    /// EventKit cannot be used at all in this process — see
    /// `CalendarEventProviding.isAvailable`.
    case unavailable(reason: String)

    public var canRead: Bool { self == .fullAccess }

    public var canCreateEvents: Bool {
        self == .fullAccess || self == .writeOnly
    }

    public var needsPrompt: Bool { self == .notDetermined }
}

/// Pure agenda rules.
public enum CalendarAgenda {

    /// Events overlapping the given day, earliest first, all-day events first.
    public static func events(
        _ events: [CalendarEvent],
        onDayOf date: Date,
        calendar: Calendar = .current
    ) -> [CalendarEvent] {
        events
            .filter { $0.occurs(onDayOf: date, calendar: calendar) }
            .sorted(by: agendaOrder)
    }

    /// Events that have not yet ended, soonest first, excluding the given day.
    public static func upcoming(
        _ events: [CalendarEvent],
        after now: Date,
        excludingDayOf referenceDate: Date? = nil,
        limit: Int = 5,
        calendar: Calendar = .current
    ) -> [CalendarEvent] {
        var candidates = events.filter { !$0.hasEnded(at: now) }

        if let referenceDate {
            candidates = candidates.filter {
                !$0.occurs(onDayOf: referenceDate, calendar: calendar)
            }
        }

        return Array(candidates.sorted(by: agendaOrder).prefix(limit))
    }

    /// The next event worth counting down to: in progress, or starting soonest.
    ///
    /// All-day events are excluded — "3 hours until All Day: Public Holiday" is
    /// noise, not information.
    public static func nextEvent(
        in events: [CalendarEvent],
        at now: Date
    ) -> CalendarEvent? {
        events
            .filter { !$0.isAllDay && !$0.hasEnded(at: now) }
            .min(by: agendaOrder)
    }

    /// Seconds until an event starts. Negative once it has started.
    public static func timeUntilStart(of event: CalendarEvent, at now: Date) -> TimeInterval {
        event.startDate.timeIntervalSince(now)
    }

    /// Days in the month of `date` that have at least one event.
    public static func daysWithEvents(
        in events: [CalendarEvent],
        monthOf date: Date,
        calendar: Calendar = .current
    ) -> Set<Int> {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return [] }

        var days: Set<Int> = []
        for event in events where event.startDate < month.end && event.endDate > month.start {
            guard let overlapStart = [event.startDate, month.start].max() else { continue }
            let overlapEnd = min(event.endDate, month.end)

            var cursor = calendar.startOfDay(for: overlapStart)
            while cursor < overlapEnd {
                days.insert(calendar.component(.day, from: cursor))
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
        }
        return days
    }

    private static func agendaOrder(_ lhs: CalendarEvent, _ rhs: CalendarEvent) -> Bool {
        if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
        if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
        if lhs.endDate != rhs.endDate { return lhs.endDate < rhs.endDate }
        return lhs.id < rhs.id
    }
}
