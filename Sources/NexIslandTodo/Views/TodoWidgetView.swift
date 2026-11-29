import NexIslandCore
import NexIslandShell
import SwiftUI

/// The Tasks dashboard: filters, quick add, and the list.
struct TodoWidgetView: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: TodoViewModel
    @FocusState private var isDraftFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let errorMessage = viewModel.errorMessage {
                IslandErrorBanner(message: errorMessage) { viewModel.dismissError() }
            }

            filterRow
            quickAddRow
            taskList
        }
    }

    // MARK: Filters

    private var filterRow: some View {
        HStack(spacing: 4) {
            ForEach(TodoFilter.allCases, id: \.self) { filter in
                IslandChip(
                    title: filter.title,
                    badge: viewModel.count(for: filter),
                    isSelected: viewModel.filter == filter
                ) {
                    viewModel.setFilter(filter)
                }
            }

            Spacer(minLength: 6)

            if viewModel.overdueCount > 0 {
                IslandTag(
                    title: "\(viewModel.overdueCount) overdue",
                    systemImage: "exclamationmark.circle",
                    tint: Color(red: 1.0, green: 0.45, blue: 0.38)
                )
            }

            Text(progressLabel)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(theme.textSecondary)

            if viewModel.filter == .completed, viewModel.hasCompletedTasks {
                IslandChip(title: "Clear", systemImage: "trash") {
                    viewModel.clearCompleted()
                }
            }
        }
    }

    private var progressLabel: String {
        let progress = viewModel.todayProgress
        guard progress.total > 0 else { return "Nothing due today" }
        return "\(progress.completed)/\(progress.total) today"
    }

    // MARK: Quick add

    private var quickAddRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(theme.accent)

            TextField("Add a task", text: $viewModel.draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(theme.textPrimary)
                .focused($isDraftFocused)
                .onSubmit { viewModel.addDraftTask() }

            priorityMenu
            dueDateMenu
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(isDraftFocused ? theme.accent.opacity(0.6) : theme.hairline, lineWidth: 1)
                }
        }
        .onTapGesture { isDraftFocused = true }
    }

    private var priorityMenu: some View {
        Menu {
            ForEach(TaskPriority.allCases.reversed(), id: \.self) { priority in
                Button {
                    viewModel.draftPriority = priority
                } label: {
                    Label(priority.title, systemImage: priority.systemImage)
                }
            }
        } label: {
            HStack(spacing: 3) {
                Circle()
                    .fill(TodoPriorityStyle.tint(for: viewModel.draftPriority))
                    .frame(width: 6, height: 6)
                Text(viewModel.draftPriority.title)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(theme.textSecondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Priority for new tasks")
    }

    private var dueDateMenu: some View {
        Menu {
            ForEach(TodoViewModel.DueDateOffer.allCases, id: \.self) { offer in
                Button(offer.title) {
                    viewModel.draftDueDate = viewModel.date(for: offer)
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "calendar")
                    .font(.system(size: 9, weight: .semibold))
                Text(draftDueLabel)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(viewModel.draftDueDate == nil ? theme.textSecondary : theme.accent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Due date for new tasks")
    }

    private var draftDueLabel: String {
        guard let date = viewModel.draftDueDate else { return "No date" }
        return viewModel.dueDateLabel(for: date)
    }

    // MARK: List

    private var taskList: some View {
        Group {
            if viewModel.visibleTasks.isEmpty {
                IslandEmptyState(
                    systemImage: emptyIcon,
                    title: emptyTitle,
                    message: emptyMessage
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(viewModel.visibleTasks) { task in
                            TodoRowView(task: task, viewModel: viewModel)
                        }
                    }
                    .padding(.bottom, 4)
                }
                .scrollIndicators(.automatic)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var emptyIcon: String {
        switch viewModel.filter {
        case .today: "checkmark.circle"
        case .upcoming: "calendar"
        case .all: "tray"
        case .completed: "archivebox"
        }
    }

    private var emptyTitle: String {
        switch viewModel.filter {
        case .today: "Nothing due today"
        case .upcoming: "Nothing scheduled"
        case .all: "No open tasks"
        case .completed: "Nothing completed yet"
        }
    }

    private var emptyMessage: String? {
        switch viewModel.filter {
        case .today: "Overdue work would show up here too."
        case .upcoming: "Tasks with a due date beyond today appear here."
        case .all: "Add one above to get started."
        case .completed: nil
        }
    }
}
