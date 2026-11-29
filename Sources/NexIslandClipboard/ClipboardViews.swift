import NexIslandCore
import NexIslandShell
import SwiftUI

struct ClipboardWidgetView: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: ClipboardViewModel
    @State private var copiedID: UUID?

    var body: some View {
        Group {
            if viewModel.isEnabled { history } else { optIn }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var optIn: some View {
        IslandEmptyState(
            systemImage: "doc.on.clipboard",
            title: "Clipboard history is off",
            message: "When on, NexIsland keeps your last 30 text clips in memory only — never on disk — and skips anything a password manager marks as secret. Quitting the app clears it.",
            actionTitle: "Turn on"
        ) { viewModel.setEnabled(true) }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(theme.textSecondary)
                TextField("Search clips", text: $viewModel.searchText)
                    .textFieldStyle(.plain).font(.system(size: 11)).foregroundStyle(theme.textPrimary)
                if viewModel.skippedConcealed > 0 {
                    IslandTag(title: "\(viewModel.skippedConcealed) secret\(viewModel.skippedConcealed == 1 ? "" : "s") skipped", systemImage: "lock")
                }
                IslandChip(title: "Clear", systemImage: "trash") { viewModel.clear() }
                IslandChip(title: "Turn off", systemImage: "power") { viewModel.setEnabled(false) }
            }

            if viewModel.visibleEntries.isEmpty {
                IslandEmptyState(
                    systemImage: "doc.on.clipboard",
                    title: viewModel.searchText.isEmpty ? "Nothing copied yet" : "No matches",
                    message: viewModel.searchText.isEmpty ? "Copy some text anywhere and it appears here." : nil
                )
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        TimelineView(.everyMinute) { context in
                            VStack(spacing: 3) {
                                ForEach(viewModel.visibleEntries) { entry in row(entry, now: context.date) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func row(_ entry: ClipboardEntry, now: Date) -> some View {
        HStack(spacing: 8) {
            Button {
                viewModel.copy(entry)
                copiedID = entry.id
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: copiedID == entry.id ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundStyle(copiedID == entry.id ? theme.accent : theme.textSecondary)
                        .frame(width: 14)
                    Text(entry.preview)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(viewModel.ageLabel(for: entry, at: now))
                        .font(.system(size: 9)).monospacedDigit()
                        .foregroundStyle(theme.textSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Copy again")

            Button { viewModel.togglePin(entry) } label: {
                Image(systemName: entry.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 9))
                    .foregroundStyle(entry.isPinned ? theme.accent : theme.textSecondary)
            }
            .buttonStyle(.plain)
            .help(entry.isPinned ? "Unpin" : "Pin — pinned clips are never pushed out")

            Button { viewModel.remove(entry) } label: {
                Image(systemName: "xmark").font(.system(size: 9)).foregroundStyle(theme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background { RoundedRectangle(cornerRadius: 7).fill(theme.fill(entry.isPinned ? 0.08 : 0.04)) }
    }
}
