import Foundation

/// A quick note. The first non-empty line is its title, like Notes.app, so
/// there is no separate title field to fill in.
public struct Note: Identifiable, Equatable, Hashable, Codable, Sendable {
    public let id: UUID
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date
    public var isPinned: Bool

    public init(id: UUID = UUID(), body: String = "", createdAt: Date = Date(), updatedAt: Date? = nil, isPinned: Bool = false) {
        self.id = id
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.isPinned = isPinned
    }

    private var lines: [String] {
        body.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    public var title: String {
        guard let first = lines.first else { return "New note" }
        return first.count > 60 ? String(first.prefix(60)) + "…" : first
    }

    public var preview: String {
        lines.dropFirst().joined(separator: " ")
    }

    public var isEmpty: Bool {
        body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum NoteQuery {

    /// Pinned first, then most recently edited.
    public static func sorted(_ notes: [Note]) -> [Note] {
        notes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// Case- and diacritic-insensitive match on every word of the query.
    public static func search(_ notes: [Note], for query: String) -> [Note] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return sorted(notes) }
        return sorted(notes.filter { note in
            terms.allSatisfy { note.body.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        })
    }
}
