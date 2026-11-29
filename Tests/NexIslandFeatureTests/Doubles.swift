import Foundation
import NexIslandCore

/// Records what was asked of it, so a module's side effects can be asserted
/// instead of inferred.
@MainActor
final class StubNotificationScheduler: IslandNotificationScheduling {

    var isAvailable: Bool = true
    var authorization: NotificationAuthorization = .authorized

    private(set) var scheduled: [IslandNotificationRequest] = []
    private(set) var cancelled: [String] = []
    private(set) var authorizationRequests = 0

    func refreshAuthorization() async {}

    @discardableResult
    func requestAuthorization() async -> NotificationAuthorization {
        authorizationRequests += 1
        return authorization
    }

    func schedule(_ request: IslandNotificationRequest) {
        scheduled.removeAll { $0.id == request.id }
        scheduled.append(request)
    }

    func cancel(id: String) {
        cancelled.append(id)
        scheduled.removeAll { $0.id == id }
    }

    func request(withID id: String) -> IslandNotificationRequest? {
        scheduled.last { $0.id == id }
    }
}

/// A calendar whose contents and permission state the test decides.
@MainActor
final class StubCalendarProvider: CalendarEventProviding {

    var isAvailable: Bool = true
    var access: CalendarAccess = .fullAccess
    var storedEvents: [CalendarEvent] = []
    var accessToGrant: CalendarAccess = .fullAccess

    private(set) var createdEvents: [(title: String, start: Date, end: Date, isAllDay: Bool)] = []
    private(set) var queryCount = 0
    private var changeHandler: (@MainActor () -> Void)?

    func refreshAccess() {}

    @discardableResult
    func requestAccess() async -> CalendarAccess {
        access = accessToGrant
        return access
    }

    func events(from start: Date, to end: Date) throws -> [CalendarEvent] {
        queryCount += 1
        guard access.canRead else { throw CalendarProviderStubError.notAuthorized }
        return storedEvents.filter { $0.startDate < end && $0.endDate > start }
    }

    func createEvent(title: String, startDate: Date, endDate: Date, isAllDay: Bool) throws {
        guard access.canCreateEvents else { throw CalendarProviderStubError.notAuthorized }
        createdEvents.append((title, startDate, endDate, isAllDay))
        storedEvents.append(
            CalendarEvent(
                id: "created-\(createdEvents.count)",
                title: title,
                startDate: startDate,
                endDate: endDate,
                isAllDay: isAllDay,
                calendarTitle: "Stub"
            )
        )
    }

    func observeChanges(_ handler: @escaping @MainActor () -> Void) {
        changeHandler = handler
    }

    func simulateExternalChange() {
        changeHandler?()
    }
}

enum CalendarProviderStubError: Error {
    case notAuthorized
}

/// In-memory preferences, so tests never touch the user's defaults.
@MainActor
final class InMemoryPreferencesStore: PreferencesStoring {
    var pomodoroConfiguration: PomodoroConfiguration = .default
    var activePomodoroSession: PomodoroSession?
    var selectedModuleID: String?
    var todoFilter: TodoFilter = .today
    var islandSettings: IslandSettings = .default
    private var values: [String: Data] = [:]

    func codableValue<Value: Codable>(_ type: Value.Type, forKey key: String) -> Value? {
        values[key].flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    func setCodableValue<Value: Codable>(_ value: Value?, forKey key: String) {
        values[key] = value.flatMap { try? JSONEncoder().encode($0) }
    }
}

/// In-memory task store, including a failure mode so error handling can be
/// exercised rather than assumed.
@MainActor
final class InMemoryTaskStore: TodoTaskStoring {

    private var tasks: [UUID: TodoTask] = [:]
    var failureToThrow: Error?

    init(tasks: [TodoTask] = []) {
        for task in tasks { self.tasks[task.id] = task }
    }

    func loadTasks() throws -> [TodoTask] {
        if let failureToThrow { throw failureToThrow }
        return tasks.values.sorted { $0.createdAt < $1.createdAt }
    }

    func save(_ task: TodoTask) throws {
        if let failureToThrow { throw failureToThrow }
        tasks[task.id] = task
    }

    func delete(id: UUID) throws {
        if let failureToThrow { throw failureToThrow }
        tasks[id] = nil
    }

    @discardableResult
    func deleteCompleted() throws -> Int {
        if let failureToThrow { throw failureToThrow }
        let completed = tasks.values.filter(\.isCompleted)
        for task in completed { tasks[task.id] = nil }
        return completed.count
    }
}

/// In-memory Pomodoro session store.
@MainActor
final class InMemorySessionStore: PomodoroSessionStoring {

    private(set) var recorded: [CompletedPomodoroSession] = []
    private let calendar: Calendar

    init(calendar: Calendar = TestClock.calendar) {
        self.calendar = calendar
    }

    func record(_ session: CompletedPomodoroSession) throws {
        recorded.append(session)
    }

    func sessions(onDayOf date: Date) throws -> [CompletedPomodoroSession] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return try sessions(from: day.start, to: day.end)
    }

    func sessions(from start: Date, to end: Date) throws -> [CompletedPomodoroSession] {
        recorded
            .filter { $0.endedAt >= start && $0.endedAt < end }
            .sorted { $0.endedAt < $1.endedAt }
    }
}

/// A clock the tests drive by hand.
@MainActor
final class TestClock {

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    var now: Date

    init(now: Date) {
        self.now = now
    }

    func advance(by interval: TimeInterval) {
        now += interval
    }

    var reader: () -> Date {
        { [self] in now }
    }
}

/// A music player the test controls.
@MainActor
final class StubMusicProvider: MusicProviding {

    let source: MusicSource
    var status: MusicProviderStatus
    var nowPlaying: NowPlaying?
    var automation: AutomationPermission
    var automationAfterPrompt: AutomationPermission = .granted

    private(set) var commands: [MusicCommand] = []
    private(set) var refreshes: [Bool] = []
    private var handler: (@MainActor (MusicSource) -> Void)?

    init(
        _ source: MusicSource,
        status: MusicProviderStatus = .notRunning,
        nowPlaying: NowPlaying? = nil,
        automation: AutomationPermission = .granted
    ) {
        self.source = source
        self.status = status
        self.nowPlaying = nowPlaying
        self.automation = automation
    }

    func refresh(allowPrompt: Bool) async {
        refreshes.append(allowPrompt)
        if allowPrompt, automation == .notDetermined {
            automation = automationAfterPrompt
        }
    }

    func perform(_ command: MusicCommand) async {
        commands.append(command)
        if command == .playPause, var track = nowPlaying {
            track.state = track.isPlaying ? .paused : .playing
            nowPlaying = track
        }
    }

    func observeChanges(_ handler: @escaping @MainActor (MusicSource) -> Void) {
        self.handler = handler
    }

    /// The player broadcast a change.
    func broadcast(_ track: NowPlaying?, status: MusicProviderStatus? = nil) {
        nowPlaying = track
        self.status = status ?? (track == nil ? .stopped : .active)
        handler?(source)
    }
}

final class StubWeatherProvider: WeatherProviding, @unchecked Sendable {
    // Touched only from @MainActor tests.
    var places: [WeatherLocation] = []
    var report: WeatherReport?
    var failure: Error?
    private(set) var reportRequests = 0
    private(set) var searches: [String] = []

    func searchLocations(matching query: String) async throws -> [WeatherLocation] {
        searches.append(query)
        if let failure { throw failure }
        return places
    }

    func report(for location: WeatherLocation, unit: TemperatureUnit) async throws -> WeatherReport {
        reportRequests += 1
        if let failure { throw failure }
        var value = report ?? WeatherReport(location: location, unit: unit, fetchedAt: Date(), temperature: 21, condition: .clear, isDay: true)
        value.location = location
        value.unit = unit
        return value
    }
}

@MainActor
final class InMemoryNoteStore: NoteStoring {
    private(set) var notes: [UUID: Note] = [:]
    private(set) var saveCount = 0
    func loadNotes() throws -> [Note] { Array(notes.values) }
    func save(_ note: Note) throws { saveCount += 1; notes[note.id] = note }
    func delete(id: UUID) throws { notes[id] = nil }
}

@MainActor
final class StubPasteboard: PasteboardAccessing {
    private(set) var changeCount = 0
    var content: PasteboardRead = .unsupported

    func read() -> PasteboardRead { content }
    func write(_ text: String) { content = .text(text); changeCount += 1 }

    /// Something else copied.
    func externalCopy(_ value: PasteboardRead) { content = value; changeCount += 1 }
}

@MainActor
final class StubSampler: SystemMetricsSampling {
    var samples: [SystemSample] = []
    private var index = 0
    func sample() -> SystemSample {
        defer { index = min(index + 1, samples.count - 1) }
        return samples[index]
    }

    static func make(at seconds: TimeInterval, busy: UInt64, idle: UInt64, battery: SystemSample.Battery? = nil) -> SystemSample {
        SystemSample(timestamp: Date(timeIntervalSince1970: seconds), cpu: .init(user: busy, system: 0, idle: idle, nice: 0),
                     memoryUsed: 4_000_000_000, memoryTotal: 16_000_000_000, battery: battery,
                     networkBytesIn: UInt64(seconds * 1000), networkBytesOut: 0)
    }
}
