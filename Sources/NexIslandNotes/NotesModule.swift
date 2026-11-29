import NexIslandCore
import NexIslandShell
import SwiftUI

@MainActor
public final class NotesModule: IslandModule {
    public let id = "notes"
    public let title = "Notes"
    public let systemImage = "note.text"

    let viewModel: NotesViewModel

    public init(store: any NoteStoring) {
        viewModel = NotesViewModel(store: store)
    }

    public func expandedContent() -> AnyView {
        AnyView(NotesWidgetView(viewModel: viewModel))
    }

    /// Persists any unsaved edit. Called when the island collapses.
    public func flush() { viewModel.flush() }
}
