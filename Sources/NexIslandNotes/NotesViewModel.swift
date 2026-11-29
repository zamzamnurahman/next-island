import Foundation
import NexIslandCore
import Observation

@MainActor
@Observable
public final class NotesViewModel {

    public private(set) var notes: [Note] = []
    public private(set) var selectedID: UUID?
    public private(set) var errorMessage: String?
    public var searchText = ""

    private let store: any NoteStoring
    private let clock: () -> Date
    private var pendingSave: Task<Void, Never>?
    private var dirty: Note?

    /// Long enough to batch a burst of typing into one write, short enough
    /// that nothing typed is lost to a quit.
    static let autosaveDelay: Duration = .milliseconds(600)

    public init(store: any NoteStoring, clock: @escaping () -> Date = { Date() }) {
        self.store = store
        self.clock = clock
        reload()
        selectedID = visibleNotes.first?.id
    }

    public var visibleNotes: [Note] { NoteQuery.search(notes, for: searchText) }

    public var selectedNote: Note? {
        selectedID.flatMap { id in notes.first { $0.id == id } }
    }

    // MARK: Intent

    public func reload() {
        do {
            notes = try store.loadNotes()
            errorMessage = nil
        } catch {
            errorMessage = "Could not load notes"
        }
    }

    public func createNote() {
        flush()
        if let current = selectedNote, current.isEmpty { return }
        let note = Note(createdAt: clock())
        notes.append(note)
        selectedID = note.id
        searchText = ""
        persist(note)
    }

    public func select(_ id: UUID) {
        guard id != selectedID else { return }
        leaveCurrentNote()
        selectedID = id
    }

    /// Edits apply to the list at once and reach the store after a pause in
    /// typing.
    public func updateBody(_ body: String) {
        guard let index = notes.firstIndex(where: { $0.id == selectedID }),
              notes[index].body != body else { return }
        notes[index].body = body
        notes[index].updatedAt = clock()
        dirty = notes[index]

        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: Self.autosaveDelay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    public func togglePin(_ id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].isPinned.toggle()
        persist(notes[index])
    }

    public func delete(_ id: UUID) {
        if dirty?.id == id { dirty = nil; pendingSave?.cancel() }
        do {
            try store.delete(id: id)
            notes.removeAll { $0.id == id }
            if selectedID == id { selectedID = visibleNotes.first?.id }
        } catch {
            errorMessage = "Could not delete the note"
        }
    }

    /// Writes any pending edit now. Called when the dashboard closes.
    public func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        guard let dirty else { return }
        self.dirty = nil
        persist(dirty)
    }

    public func dismissError() { errorMessage = nil }

    // MARK: Helpers

    /// A note left empty is removed rather than kept as a blank row.
    private func leaveCurrentNote() {
        flush()
        if let current = selectedNote, current.isEmpty { delete(current.id) }
    }

    private func persist(_ note: Note) {
        do {
            try store.save(note)
        } catch {
            errorMessage = "Could not save the note"
        }
    }

    public func timestamp(for note: Note) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        if calendar.isDateInToday(note.updatedAt) {
            formatter.timeStyle = .short
        } else {
            formatter.setLocalizedDateFormatFromTemplate("d MMM")
        }
        return formatter.string(from: note.updatedAt)
    }
}
