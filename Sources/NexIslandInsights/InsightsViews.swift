import NexIslandCore
import NexIslandShell
import SwiftUI

struct InsightsView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: InsightsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let errorMessage = viewModel.errorMessage {
                IslandErrorBanner(message: errorMessage) { viewModel.refresh() }
            }
            if let summary = viewModel.summary, let week = viewModel.week {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.greeting)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.textPrimary)
                    Text(summary.headline)
                        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                }
                HStack(alignment: .top, spacing: 10) {
                    stats(summary)
                    chart(week).frame(width: 270)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func stats(_ summary: DailySummary) -> some View {
        VStack(spacing: 8) {
            StatRow(systemImage: "checklist", tint: theme.accent, title: "Tasks",
                    value: "\(summary.tasksCompleted) done",
                    detail: summary.tasksOverdue > 0
                        ? "\(summary.tasksOpen) open · \(summary.tasksOverdue) overdue"
                        : "\(summary.tasksOpen) open")
            StatRow(systemImage: "timer", tint: .green, title: "Focus",
                    value: InsightsViewModel.duration(summary.focusTime),
                    detail: "\(summary.focusSessions) session\(summary.focusSessions == 1 ? "" : "s")")
            if viewModel.calendarConnected, let total = summary.eventsTotal {
                StatRow(systemImage: "calendar", tint: .orange, title: "Calendar",
                        value: "\(summary.eventsRemaining ?? 0) of \(total) left",
                        detail: summary.nextEvent.map { "Next: \($0.title)" } ?? "Nothing else today")
            } else {
                StatRow(systemImage: "calendar", tint: .orange, title: "Calendar",
                        value: "—", detail: "Connect in the Calendar tab")
            }
        }
    }

    private func chart(_ week: FocusWeek) -> some View {
        let peak = max(week.days.map(\.focusTime).max() ?? 0, 25 * 60)
        return IslandCard {
            VStack(alignment: .leading, spacing: 8) {
                IslandSectionHeader("Focus this week", trailingText: InsightsViewModel.duration(week.totalFocus))
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(week.days) { day in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(viewModel.isToday(day.date) ? theme.accent : theme.accent.opacity(0.45))
                                .frame(height: max(2, 70 * day.focusTime / peak))
                                .help("\(InsightsViewModel.duration(day.focusTime)), \(day.sessions) session\(day.sessions == 1 ? "" : "s")")
                            Text(viewModel.weekdayLabel(day.date))
                                .font(.system(size: 9, weight: viewModel.isToday(day.date) ? .bold : .regular))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 86, alignment: .bottom)
                HStack(spacing: 12) {
                    Label(week.streak == 1 ? "1-day streak" : "\(week.streak)-day streak", systemImage: "flame")
                    if let best = week.best {
                        Text("Best: \(viewModel.weekdayLabel(best.date)) \(InsightsViewModel.duration(best.focusTime))")
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
            }
        }
    }
}

private struct StatRow: View {
    @Environment(\.islandTheme) private var theme
    let systemImage: String
    let tint: Color
    let title: String
    let value: String
    let detail: String

    var body: some View {
        IslandCard {
            HStack(spacing: 10) {
                Image(systemName: systemImage).font(.system(size: 13)).foregroundStyle(tint).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(theme.textSecondary)
                    Text(value).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(theme.textPrimary)
                }
                Spacer(minLength: 6)
                Text(detail).font(.system(size: 10)).foregroundStyle(theme.textSecondary).lineLimit(1)
            }
        }
    }
}
