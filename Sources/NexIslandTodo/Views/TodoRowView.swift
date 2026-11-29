import NexIslandCore
import NexIslandShell
import SwiftUI

/// One task: checkbox, title, metadata, and an inline editor on disclosure.
struct TodoRowView: View {

    @Environment(\.islandTheme) private var theme

    let task: TodoTask
    let viewModel: TodoViewModel

    @State private var isHovering = false

    private var isEditing: Bool { viewModel.editingTaskID == task.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            summaryRow

            if isEditing {
                TodoTaskEditor(
                    task: task,
                    dueDateLabel: { viewModel.dueDateLabel(for: $0) },
                    onCommit: { viewModel.update($0) },
                    onDelete: { viewModel.delete(task) },
                    onClose: { viewModel.editingTaskID = nil }
                )
                .padding(.leading, 22)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(isEditing ? 0.07 : (isHovering ? 0.05 : 0)))
        }
        .onHover { hovering in
            withAnimation(IslandAnimation.hover) { isHovering = hovering }
        }
    }

    // MARK: Summary

    private var summaryRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            checkbox

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(task.isCompleted ? theme.textSecondary : theme.textPrimary)
                    .strikethrough(task.isCompleted, color: theme.textSecondary)
                    .lineLimit(isEditing ? nil : 1)

                if !metadata.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(metadata, id: \.id) { $0.view }
                    }
                }
            }

            Spacer(minLength: 4)

            if isHovering || isEditing {
                Button {
                    withAnimation(IslandAnimation.content) {
                        viewModel.editingTaskID = isEditing ? nil : task.id
                    }
                } label: {
                    Image(systemName: isEditing ? "chevron.up" : "slider.horizontal.3")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .help(isEditing ? "Close" : "Edit task")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(IslandAnimation.content) {
                viewModel.editingTaskID = isEditing ? nil : task.id
            }
        }
    }

    private var checkbox: some View {
        Button {
            viewModel.toggleCompletion(of: task)
        } label: {
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 13))
                .foregroundStyle(
                    task.isCompleted
                        ? theme.accent
                        : TodoPriorityStyle.tint(for: task.priority).opacity(0.85)
                )
        }
        .buttonStyle(.plain)
        .help(task.isCompleted ? "Mark as not done" : "Mark as done")
    }

    /// Chips under the title: priority (unless medium), due date, category, notes.
    private var metadata: [IdentifiedView] {
        var items: [IdentifiedView] = []

        if task.priority != .medium, !task.isCompleted {
            items.append(
                IdentifiedView(id: "priority") {
                    IslandTag(
                        title: task.priority.title,
                        systemImage: task.priority.systemImage,
                        tint: TodoPriorityStyle.tint(for: task.priority)
                    )
                }
            )
        }

        if let dueDate = task.dueDate {
            let overdue = task.isOverdue()
            items.append(
                IdentifiedView(id: "due") {
                    IslandTag(
                        title: viewModel.dueDateLabel(for: dueDate),
                        systemImage: overdue ? "exclamationmark.circle" : "calendar",
                        tint: overdue ? Color(red: 1.0, green: 0.45, blue: 0.38) : nil
                    )
                }
            )
        }

        if let category = task.category, !category.isEmpty {
            items.append(
                IdentifiedView(id: "category") {
                    IslandTag(title: category, systemImage: "tag")
                }
            )
        }

        if task.hasDetails {
            items.append(
                IdentifiedView(id: "notes") {
                    IslandTag(title: "Notes", systemImage: "text.alignleft")
                }
            )
        }

        return items
    }
}

/// Lets a small, heterogeneous set of chips be built in a loop without
/// reaching for `AnyView` at every call site.
struct IdentifiedView: Identifiable {
    let id: String
    let view: AnyView

    init<Content: View>(id: String, @ViewBuilder content: () -> Content) {
        self.id = id
        self.view = AnyView(content())
    }
}
