import NexIslandCore
import NexIslandShell
import SwiftUI

struct NotesWidgetView: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: NotesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let errorMessage = viewModel.errorMessage {
                IslandErrorBanner(message: errorMessage) { viewModel.dismissError() }
            }
            HStack(alignment: .top, spacing: 12) {
                list.frame(width: 210)
                editor
            }
        }
        .onDisappear { viewModel.flush() }
    }

    private var list: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(theme.textSecondary)
                TextField("Search", text: $viewModel.searchText)
                    .textFieldStyle(.plain).font(.system(size: 11)).foregroundStyle(theme.textPrimary)
                Button(action: viewModel.createNote) {
                    Image(systemName: "square.and.pencil").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.accent)
                }
                .buttonStyle(.plain)
                .help("New note (⌘N)")
                .keyboardShortcut("n", modifiers: .command)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background { RoundedRectangle(cornerRadius: 8).fill(theme.fill(0.06)) }

            if viewModel.visibleNotes.isEmpty {
                IslandEmptyState(
                    systemImage: "note.text",
                    title: viewModel.searchText.isEmpty ? "No notes" : "No matches",
                    actionTitle: viewModel.searchText.isEmpty ? "New note" : nil,
                    action: viewModel.createNote
                )
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(viewModel.visibleNotes) { note in row(note) }
                    }
                }
            }
        }
    }

    private func row(_ note: Note) -> some View {
        let selected = note.id == viewModel.selectedID
        return Button { viewModel.select(note.id) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if note.isPinned { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(theme.accent) }
                    Text(note.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(theme.textPrimary)
                }
                HStack(spacing: 4) {
                    Text(viewModel.timestamp(for: note))
                    Text(note.preview).lineLimit(1)
                }
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background { RoundedRectangle(cornerRadius: 7).fill(theme.fill(selected ? 0.12 : 0)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(note.isPinned ? "Unpin" : "Pin") { viewModel.togglePin(note.id) }
            Button("Delete", role: .destructive) { viewModel.delete(note.id) }
        }
    }

    @ViewBuilder
    private var editor: some View {
        if let note = viewModel.selectedNote {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(viewModel.timestamp(for: note)).font(.system(size: 10)).foregroundStyle(theme.textSecondary)
                    Spacer()
                    IslandChip(title: note.isPinned ? "Pinned" : "Pin", systemImage: "pin", isSelected: note.isPinned) {
                        viewModel.togglePin(note.id)
                    }
                    IslandChip(title: "Delete", systemImage: "trash") { viewModel.delete(note.id) }
                }
                TextEditor(text: Binding(get: { note.body }, set: { viewModel.updateBody($0) }))
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background { RoundedRectangle(cornerRadius: 8).fill(theme.fill(0.04)) }
                    .id(note.id)
            }
        } else {
            IslandEmptyState(systemImage: "note.text", title: "Select or create a note")
        }
    }
}
