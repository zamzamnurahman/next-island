import NexIslandCore
import NexIslandShell
import SwiftUI

/// Month grid with an event marker per day.
struct MonthGridView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: CalendarViewModel

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        VStack(spacing: 6) {
            header
            weekdayHeader
            grid
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(viewModel.monthLabel(for: viewModel.visibleMonth))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            Spacer(minLength: 4)

            IslandChip(title: "Today") { viewModel.showCurrentMonth() }

            Button { viewModel.showMonth(offsetBy: -1) } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.plain)

            Button { viewModel.showMonth(offsetBy: 1) } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(theme.textSecondary)
    }

    private var weekdayHeader: some View {
        HStack(spacing: 2) {
            ForEach(Array(viewModel.weekdaySymbols.enumerated()), id: \.offset) { symbol in
                Text(symbol.element)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(Array(viewModel.monthGridDays.enumerated()), id: \.offset) { cell in
                if let day = cell.element {
                    DayCell(
                        day: day,
                        number: viewModel.dayNumber(of: day),
                        isToday: viewModel.isToday(day),
                        isSelected: viewModel.isSelected(day),
                        hasEvents: viewModel.daysWithEvents.contains(viewModel.dayNumber(of: day)),
                        theme: theme
                    ) {
                        viewModel.select(day: day)
                    }
                } else {
                    Color.clear.frame(height: 24)
                }
            }
        }
    }
}

private struct DayCell: View {

    let day: Date
    let number: Int
    let isToday: Bool
    let isSelected: Bool
    let hasEvents: Bool
    let theme: IslandTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text("\(number)")
                    .font(.system(size: 10, weight: isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? theme.accent : theme.textPrimary)

                Circle()
                    .fill(hasEvents ? theme.accent : .clear)
                    .frame(width: 3, height: 3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.14 : 0))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(isToday ? theme.accent.opacity(0.5) : .clear, lineWidth: 1)
                    }
            }
        }
        .buttonStyle(.plain)
    }
}
