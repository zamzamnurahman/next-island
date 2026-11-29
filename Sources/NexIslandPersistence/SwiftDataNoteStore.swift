import Foundation
import NexIslandCore
import SwiftData

@MainActor
public final class SwiftDataNoteStore: NoteStoring {

    private let context: ModelContext

    public init(stack: IslandDataStack) {
        context = stack.context
    }

    public func loadNotes() throws -> [Note] {
        try context.fetch(FetchDescriptor<NoteRecord>()).map(\.domainValue)
    }

    public func save(_ note: Note) throws {
        let id = note.id
        var descriptor = FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            existing.apply(note)
        } else {
            context.insert(NoteRecord(note))
        }
        try context.save()
    }

    public func delete(id: UUID) throws {
        let descriptor = FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.id == id })
        for record in try context.fetch(descriptor) { context.delete(record) }
        try context.save()
    }
}
