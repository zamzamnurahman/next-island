import AppKit
import EventKit
import Foundation
import NexIslandCore

public enum CalendarProviderError: LocalizedError {
    case unavailable(String)
    case notAuthorized
    case noDefaultCalendar

    public var errorDescription: String? {
        switch self {
        case .unavailable(let reason): reason
        case .notAuthorized: "NexIsland does not have permission to use your calendar."
        case .noDefaultCalendar: "There is no default calendar to add events to."
        }
    }
}

/// EventKit implementation of `CalendarEventProviding`.
///
/// ## Why the availability guard exists
/// Requesting calendar access without the matching usage description in
/// `Info.plist` terminates the process — macOS treats it as a programming error,
/// not a denial. The binary from `swift run` has no `Info.plist` at all, so the
/// provider reports itself unavailable there and the UI explains why, instead of
/// the app dying the first time the Calendar tab is opened.
@MainActor
public final class EventKitCalendarProvider: NSObject, CalendarEventProviding {

    public let isAvailable: Bool
    public private(set) var access: CalendarAccess

    private let store = EKEventStore()
    private var changeHandler: (@MainActor () -> Void)?

    private static let usageDescriptionKeys = [
        "NSCalendarsFullAccessUsageDescription",
        "NSCalendarsUsageDescription"
    ]

    public override init() {
        let hasBundle = Bundle.main.bundleIdentifier?.isEmpty == false
        let hasUsageDescription = Self.usageDescriptionKeys.contains {
            Bundle.main.object(forInfoDictionaryKey: $0) != nil
        }

        if hasBundle && hasUsageDescription {
            isAvailable = true
            access = Self.map(EKEventStore.authorizationStatus(for: .event))
        } else {
            isAvailable = false
            access = .unavailable(
                reason: "Calendar access needs a bundled app. Build with scripts/make-app.sh."
            )
        }

        super.init()

        if isAvailable {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(eventStoreChanged),
                name: .EKEventStoreChanged,
                object: store
            )
        } else {
            IslandLog.app.notice("Calendar unavailable: no bundle identifier or usage description")
        }
    }

    // MARK: Access

    public func refreshAccess() {
        guard isAvailable else { return }
        access = Self.map(EKEventStore.authorizationStatus(for: .event))
    }

    @discardableResult
    public func requestAccess() async -> CalendarAccess {
        guard isAvailable else { return access }

        // The callback form, not the async one: before the macOS 26 SDK
        // `EKEventStore` is not `Sendable`, and awaiting its async method from
        // the main actor would send the store across isolation. Only a
        // message string comes back here.
        let failure: String? = await withCheckedContinuation { continuation in
            store.requestFullAccessToEvents { _, error in
                continuation.resume(returning: error?.localizedDescription)
            }
        }
        if let failure {
            IslandLog.app.error("Calendar access request failed: \(failure, privacy: .public)")
        }

        refreshAccess()
        return access
    }

    // MARK: Reading

    public func events(from start: Date, to end: Date) throws -> [CalendarEvent] {
        guard isAvailable else {
            throw CalendarProviderError.unavailable("Calendar access needs a bundled app.")
        }
        guard access.canRead else { throw CalendarProviderError.notAuthorized }
        guard end > start else { return [] }

        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap(Self.map)
    }

    // MARK: Writing

    public func createEvent(title: String, startDate: Date, endDate: Date, isAllDay: Bool) throws {
        guard isAvailable else {
            throw CalendarProviderError.unavailable("Calendar access needs a bundled app.")
        }
        guard access.canCreateEvents else { throw CalendarProviderError.notAuthorized }
        guard let calendar = store.defaultCalendarForNewEvents else {
            throw CalendarProviderError.noDefaultCalendar
        }

        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = startDate
        event.endDate = max(endDate, startDate.addingTimeInterval(60))
        event.isAllDay = isAllDay
        event.calendar = calendar

        try store.save(event, span: .thisEvent, commit: true)
        IslandLog.app.info("Created a calendar event")
    }

    // MARK: Change notifications

    public func observeChanges(_ handler: @escaping @MainActor () -> Void) {
        changeHandler = handler
    }

    @objc private func eventStoreChanged() {
        changeHandler?()
    }

    // MARK: Mapping

    private static func map(_ status: EKAuthorizationStatus) -> CalendarAccess {
        switch status {
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied: .denied
        case .fullAccess: .fullAccess
        case .writeOnly: .writeOnly
        case .authorized: .fullAccess
        @unknown default: .denied
        }
    }

    private static func map(_ event: EKEvent) -> CalendarEvent? {
        // `startDate` and `endDate` are implicitly unwrapped optionals in
        // EventKit; an event missing either is unusable rather than fatal.
        guard let start = event.startDate, let end = event.endDate else { return nil }

        // Every occurrence of a repeating event shares one identifier, so the
        // start date is folded in to keep list identities unique.
        let base = event.eventIdentifier ?? event.calendarItemIdentifier
        let identifier = "\(base)#\(Int(start.timeIntervalSince1970))"

        return CalendarEvent(
            id: identifier,
            title: event.title ?? "(No title)",
            startDate: start,
            endDate: end,
            isAllDay: event.isAllDay,
            location: event.location,
            calendarTitle: event.calendar?.title ?? "",
            calendarColor: components(of: event.calendar?.color),
            notes: event.notes,
            url: event.url
        )
    }

    private static func components(of color: NSColor?) -> CalendarEvent.ColorComponents? {
        guard let converted = color?.usingColorSpace(.sRGB) else { return nil }
        return CalendarEvent.ColorComponents(
            red: Double(converted.redComponent),
            green: Double(converted.greenComponent),
            blue: Double(converted.blueComponent),
            alpha: Double(converted.alphaComponent)
        )
    }
}
