import Foundation
import NexIslandCore
import Observation

@MainActor
@Observable
public final class WeatherViewModel {

    public private(set) var location: WeatherLocation?
    public private(set) var unit: TemperatureUnit
    public private(set) var report: WeatherReport?
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?

    public var query = ""
    public private(set) var results: [WeatherLocation] = []
    public private(set) var isSearching = false
    public var isChoosingLocation = false

    private let provider: any WeatherProviding
    private let preferences: any PreferencesStoring
    private let clock: () -> Date
    private var periodicTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    enum Key {
        static let location = "weather.location"
        static let unit = "weather.unit"
        static let report = "weather.report"
    }

    public init(
        provider: any WeatherProviding,
        preferences: any PreferencesStoring,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.provider = provider
        self.preferences = preferences
        self.clock = clock
        self.location = preferences.codableValue(WeatherLocation.self, forKey: Key.location)
        self.unit = preferences.codableValue(TemperatureUnit.self, forKey: Key.unit) ?? .preferred()

        // Show the last report straight away, even if stale; a refresh
        // replaces it. A blank card while the network wakes up is worse.
        let cached = preferences.codableValue(WeatherReport.self, forKey: Key.report)
        if let cached, cached.location == location, cached.unit == unit { report = cached }
    }

    public var hasLocation: Bool { location != nil }

    // MARK: Refreshing

    /// Called when the dashboard opens: only goes to the network if needed.
    public func refreshIfStale() async {
        guard location != nil else { return }
        if let report, !report.isStale(at: clock()) { return }
        await refresh()
    }

    public func refresh() async {
        guard let location, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let fresh = try await provider.report(for: location, unit: unit)
            // The user may have switched city while this was in flight.
            guard fresh.location == self.location, fresh.unit == self.unit else { return }
            report = fresh
            errorMessage = nil
            preferences.setCodableValue(fresh, forKey: Key.report)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Weather is unavailable right now."
        }
    }

    /// Keeps the compact temperature current: one request an hour, and only
    /// while a location is set. Weather does not change faster than that in a
    /// way the notch needs to show.
    public func startPeriodicRefresh(every interval: TimeInterval = 60 * 60) {
        periodicTask?.cancel()
        periodicTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshIfStale()
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    public func stopPeriodicRefresh() {
        periodicTask?.cancel()
        periodicTask = nil
    }

    // MARK: Location

    /// Debounced: a request per keystroke would be rude to a free service.
    public func updateQuery(_ text: String) {
        query = text
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            results = []
            isSearching = false
            return
        }
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.search(trimmed)
        }
    }

    func search(_ text: String) async {
        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await provider.searchLocations(matching: text)
            guard query.trimmingCharacters(in: .whitespacesAndNewlines) == text else { return }
            results = found
            errorMessage = nil
        } catch {
            results = []
            errorMessage = "Could not search for places."
        }
    }

    public func choose(_ newLocation: WeatherLocation) async {
        location = newLocation
        preferences.setCodableValue(newLocation, forKey: Key.location)
        isChoosingLocation = false
        query = ""
        results = []
        report = nil
        await refresh()
    }

    public func forgetLocation() {
        location = nil
        report = nil
        preferences.setCodableValue(Optional<WeatherLocation>.none, forKey: Key.location)
        preferences.setCodableValue(Optional<WeatherReport>.none, forKey: Key.report)
    }

    public func setUnit(_ newUnit: TemperatureUnit) async {
        guard newUnit != unit else { return }
        unit = newUnit
        preferences.setCodableValue(newUnit, forKey: Key.unit)
        report = nil
        await refresh()
    }

    // MARK: Formatting

    public func hourLabel(_ date: Date) -> String {
        guard let zone = report?.locationTimeZone else { return "" }
        let formatter = DateFormatter()
        formatter.timeZone = zone
        formatter.setLocalizedDateFormatFromTemplate("j")
        return formatter.string(from: date)
    }

    public func dayLabel(_ date: Date, index: Int) -> String {
        if index == 0 { return "Today" }
        let formatter = DateFormatter()
        formatter.timeZone = report?.locationTimeZone ?? .current
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: date)
    }

    public func updatedLabel(at now: Date) -> String {
        guard let report else { return "" }
        let minutes = Int(now.timeIntervalSince(report.fetchedAt) / 60)
        if minutes < 1 { return "Updated just now" }
        if minutes < 60 { return "Updated \(minutes) min ago" }
        return "Updated \(minutes / 60) h ago"
    }
}
