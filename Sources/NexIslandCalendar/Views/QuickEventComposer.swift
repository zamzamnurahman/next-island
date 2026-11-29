import NexIslandCore
import NexIslandShell
import SwiftUI

/// Minimal "add an event" row: title, start, duration.
struct QuickEventComposer: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: CalendarViewModel
    @FocusState private var isTitleFocused: Bool

    private let durations = [15, 30, 45, 60, 90]

    var body: some View {
        IslandCard {
            VStack(alignment: .leading, spacing: 7) {
                TextField("Event title", text: $viewModel.draftTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textPrimary)
                    .focused($isTitleFocused)
                    .onSubmit { viewModel.createDraftEvent() }

                HStack(spacing: 8) {
                    DatePicker(
                        "",
                        selection: $viewModel.draftStart,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .font(.system(size: 10))
                    .fixedSize()

                    Menu {
                        ForEach(durations, id: \.self) { minutes in
                            Button("\(minutes) min") { viewModel.draftDurationMinutes = minutes }
                        }
                    } label: {
                        Text("\(viewModel.draftDurationMinutes) min")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()

                    Spacer(minLength: 4)

                    IslandChip(title: "Cancel") { viewModel.cancelComposing() }
                    IslandChip(title: "Add", systemImage: "plus", isSelected: true) {
                        viewModel.createDraftEvent()
                    }
                }
            }
        }
        .onAppear { isTitleFocused = true }
    }
}
