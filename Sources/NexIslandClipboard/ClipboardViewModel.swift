import Foundation
import NexIslandCore
import Observation

@MainActor
@Observable
public final class ClipboardViewModel {

    public private(set) var history = ClipboardHistory(capacity: 30)
    public private(set) var isEnabled: Bool
    /// How many secrets were deliberately not recorded — shown so the user can
    /// see the filter working, without ever showing what was filtered.
    public private(set) var skippedConcealed = 0
    public var searchText = ""

    private let pasteboard: any PasteboardAccessing
    private let preferences: any PreferencesStoring
    private let clock: () -> Date
    private var lastChangeCount: Int
    private var ownWriteChangeCount: Int?
    private var watchTask: Task<Void, Never>?

    static let enabledKey = "clipboard.enabled"
    /// macOS posts no notification when the clipboard changes, so it has to be
    /// checked. A one-second read of a single integer is the cheapest way.
    public static let pollInterval: Duration = .seconds(1)

    public init(
        pasteboard: any PasteboardAccessing,
        preferences: any PreferencesStoring,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.pasteboard = pasteboard
        self.preferences = preferences
        self.clock = clock
        self.isEnabled = preferences.codableValue(Bool.self, forKey: Self.enabledKey) ?? false
        self.lastChangeCount = pasteboard.changeCount
        if isEnabled { startWatching() }
    }

    public var visibleEntries: [ClipboardEntry] {
        let entries = history.ordered
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return entries }
        return entries.filter { $0.text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    // MARK: Switch

    /// Opt-in. History is the kind of feature that should never start
    /// recording because someone installed an app.
    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        preferences.setCodableValue(enabled, forKey: Self.enabledKey)
        if enabled {
            lastChangeCount = pasteboard.changeCount
            startWatching()
        } else {
            stopWatching()
            history = ClipboardHistory(capacity: history.capacity)
            skippedConcealed = 0
        }
    }

    // MARK: Watching

    public func startWatching() {
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.checkForChanges()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    public func stopWatching() {
        watchTask?.cancel()
        watchTask = nil
    }

    /// One poll. Exposed so tests can drive it without a clock.
    public func checkForChanges() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count

        // Copying a clip back from the list is not a new clip.
        if let own = ownWriteChangeCount, own == count {
            ownWriteChangeCount = nil
            return
        }

        switch pasteboard.read() {
        case .text(let text): history.record(text, at: clock())
        case .concealed: skippedConcealed += 1
        case .unsupported: break
        }
    }

    // MARK: Entries

    public func copy(_ entry: ClipboardEntry) {
        pasteboard.write(entry.text)
        ownWriteChangeCount = pasteboard.changeCount
        lastChangeCount = pasteboard.changeCount
        history.record(entry.text, at: clock())
    }

    public func togglePin(_ entry: ClipboardEntry) { history.togglePin(entry.id) }
    public func remove(_ entry: ClipboardEntry) { history.remove(entry.id) }
    public func clear() { history.clearUnpinned() }

    public func ageLabel(for entry: ClipboardEntry, at now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(entry.copiedAt))
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        if seconds < 86_400 { return "\(seconds / 3600)h" }
        return "\(seconds / 86_400)d"
    }
}
