import Foundation

public struct ClipboardEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var text: String
    public var copiedAt: Date
    public var isPinned: Bool

    public init(id: UUID = UUID(), text: String, copiedAt: Date, isPinned: Bool = false) {
        self.id = id; self.text = text; self.copiedAt = copiedAt; self.isPinned = isPinned
    }

    /// Single line, whitespace collapsed, for the list.
    public var preview: String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// Recent text clips. Memory only, by design: clipboard contents are some of the
/// most sensitive data on a Mac, and nothing here is written to disk.
public struct ClipboardHistory: Equatable, Sendable {

    public private(set) var entries: [ClipboardEntry] = []
    public let capacity: Int

    public static let maximumLength = 20_000

    public init(capacity: Int = 30) { self.capacity = max(1, capacity) }

    /// Adds a clip at the top. Copying something already in the list moves it
    /// up instead of duplicating it, keeping its pin. Blank text is ignored, and
    /// very large clips are refused rather than truncated: a half-pasted
    /// document is worse than none.
    @discardableResult
    public mutating func record(_ text: String, at date: Date) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.count <= Self.maximumLength else { return false }

        var pinned = false
        if let index = entries.firstIndex(where: { $0.text == text }) {
            pinned = entries[index].isPinned
            entries.remove(at: index)
        }
        entries.insert(ClipboardEntry(text: text, copiedAt: date, isPinned: pinned), at: 0)
        trim()
        return true
    }

    public mutating func togglePin(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].isPinned.toggle()
    }

    public mutating func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
    }

    /// Clears everything except pinned clips.
    public mutating func clearUnpinned() {
        entries.removeAll { !$0.isPinned }
    }

    /// Pinned clips first, then most recent.
    public var ordered: [ClipboardEntry] {
        entries.filter(\.isPinned) + entries.filter { !$0.isPinned }
    }

    /// Drops the oldest *unpinned* clips past capacity; pins are never evicted.
    private mutating func trim() {
        while entries.count > capacity, let index = entries.lastIndex(where: { !$0.isPinned }) {
            entries.remove(at: index)
        }
    }
}
