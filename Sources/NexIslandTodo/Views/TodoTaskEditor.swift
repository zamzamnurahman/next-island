import NexIslandCore
import NexIslandShell
import SwiftUI

/// Inline editor for a single task.
///
/// Edits a local draft and commits at natural points — submitting a field,
/// changing a control, closing the editor — rather than writing to the store on
/// every keystroke.
struct TodoTaskEditor: View {

    @Environment(\.islandTheme) private var theme

    @State private var draft: TodoTask
    @State private var hasDueDate: Bool

    private let dueDateLabel: (Date) -> String
    private let onCommit: (TodoTask) -> Void
    private let onDelete: () -> Void
    private let onClose: () -> Void

    init(
        task: TodoTask,
        dueDateLabel: @escaping (Date) -> String,
        onCommit: @escaping (TodoTask) -> Void,
        onDelete: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        _draft = State(initialValue: task)
        _hasDueDate = State(initialValue: task.dueDate != nil)
        self.dueDateLabel = dueDateLabel
        self.onCommit = onCommit
        self.onDelete = onDelete
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            field(placeholder: "Title", text: $draft.title)

            field(placeholder: "Notes", text: $draft.details, axis: .vertical)
                .lineLimit(1...3)

            HStack(spacing: 8) {
                priorityPicker
                dueDateControls
                categoryField
                Spacer(minLength: 4)
                deleteButton
                doneButton
            }
        }
        .padding(.top, 2)
    }

    // MARK: Controls

    private func field(placeholder: String, text: Binding<String>, axis: Axis = .horizontal) -> some View {
        TextField(placeholder, text: text, axis: axis)
            .textFieldStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            }
            .onSubmit(commit)
    }

    private var priorityPicker: some View {
        Menu {
            ForEach(TaskPriority.allCases.reversed(), id: \.self) { priority in
                Button {
                    draft.priority = priority
                    commit()
                } label: {
                    Label(priority.title, systemImage: priority.systemImage)
                }
            }
        } label: {
            HStack(spacing: 3) {
                Circle()
                    .fill(TodoPriorityStyle.tint(for: draft.priority))
                    .frame(width: 6, height: 6)
                Text(draft.priority.title)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(theme.textSecondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var dueDateControls: some View {
        HStack(spacing: 5) {
            Toggle(isOn: Binding(get: { hasDueDate }, set: { setDueDateEnabled($0) })) {
                Image(systemName: "calendar")
                    .font(.system(size: 9, weight: .semibold))
            }
            .toggleStyle(.button)
            .buttonStyle(.plain)
            .foregroundStyle(hasDueDate ? theme.accent : theme.textSecondary)
            .help(hasDueDate ? "Remove due date" : "Add a due date")

            if hasDueDate {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { draft.dueDate ?? Date() },
                        set: { draft.dueDate = $0; commit() }
                    ),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                .datePickerStyle(.field)
                .font(.system(size: 10))
                .fixedSize()
            }
        }
    }

    private var categoryField: some View {
        TextField(
            "Category",
            text: Binding(
                get: { draft.category ?? "" },
                set: { draft.category = $0.isEmpty ? nil : $0 }
            )
        )
        .textFieldStyle(.plain)
        .font(.system(size: 10))
        .foregroundStyle(theme.textPrimary)
        .frame(width: 80)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.06))
        }
        .onSubmit(commit)
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            onDelete()
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.38))
        }
        .buttonStyle(.plain)
        .help("Delete task")
    }

    private var doneButton: some View {
        IslandChip(title: "Done", isSelected: true) {
            commit()
            onClose()
        }
    }

    // MARK: Editing

    private func setDueDateEnabled(_ enabled: Bool) {
        hasDueDate = enabled
        if enabled {
            draft.dueDate = draft.dueDate ?? Date().addingTimeInterval(60 * 60)
        } else {
            draft.dueDate = nil
        }
        commit()
    }

    private func commit() {
        var cleaned = draft
        cleaned.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // An empty title would make the task unreachable in the list, so the
        // edit is simply not committed.
        guard !cleaned.title.isEmpty else { return }
        cleaned.category = draft.category?.trimmingCharacters(in: .whitespaces)
        if cleaned.category?.isEmpty == true { cleaned.category = nil }
        onCommit(cleaned)
    }
}
