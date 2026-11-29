import Foundation

@MainActor
public protocol NoteStoring: AnyObject {
    func loadNotes() throws -> [Note]
    func save(_ note: Note) throws
    func delete(id: UUID) throws
}
