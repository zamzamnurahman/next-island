import Foundation

/// Calendar port.
///
/// Implemented over EventKit in `NexIslandCalendar`, and by a fixture in tests.
@MainActor
public protocol CalendarEventProviding: AnyObject {

    /// `false` when EventKit cannot be used in this process — notably a binary
    /// without the calendar usage descriptions in its `Info.plist`, where
    /// requesting access would terminate the app rather than prompt.
    var isAvailable: Bool { get }

    var access: CalendarAccess { get }

    func refreshAccess()

    @discardableResult
    func requestAccess() async -> CalendarAccess

    /// Events overlapping the given range.
    func events(from start: Date, to end: Date) throws -> [CalendarEvent]

    /// Creates an event in the user's default calendar.
    func createEvent(title: String, startDate: Date, endDate: Date, isAllDay: Bool) throws

    /// Fires when the user's calendar data changes elsewhere.
    func observeChanges(_ handler: @escaping @MainActor () -> Void)
}
