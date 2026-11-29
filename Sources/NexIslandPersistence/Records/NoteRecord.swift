import Foundation
import NexIslandCore
import SwiftData

@Model
public final class NoteRecord {
    @Attribute(.unique) public var id: UUID
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date
    public var isPinned: Bool

    public init(_ note: Note) {
        id = note.id
        body = note.body
        createdAt = note.createdAt
        updatedAt = note.updatedAt
        isPinned = note.isPinned
    }

    public func apply(_ note: Note) {
        body = note.body
        updatedAt = note.updatedAt
        isPinned = note.isPinned
    }

    public var domainValue: Note {
        Note(id: id, body: body, createdAt: createdAt, updatedAt: updatedAt, isPinned: isPinned)
    }
}
