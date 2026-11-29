import NexIslandCore
import NexIslandShell
import SwiftUI

/// Countdown to the next event.
///
/// Driven by a `TimelineView` on a one-second schedule rather than a timer, so
/// it stops updating by itself whenever the island is collapsed.
struct NextEventCard: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: CalendarViewModel
    let event: CalendarEvent

    var body: some View {
        IslandCard {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 10) {
                    Image(systemName: event.isInProgress(at: context.date) ? "dot.radiowaves.left.and.right" : "clock")
                        .font(.system(size: 14))
                        .foregroundStyle(CalendarEventStyle.tint(for: event, fallback: theme.accent))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)

                        Text(subtitle(at: context.date))
                            .font(.system(size: 10))
                            .foregroundStyle(theme.textSecondary)
                    }

                    Spacer(minLength: 4)

                    Text(countdown(at: context.date))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(theme.textPrimary)
                }
            }
        }
    }

    private func subtitle(at now: Date) -> String {
        let day = viewModel.dayLabel(for: event.startDate)
        let time = viewModel.timeLabel(for: event)
        if event.isInProgress(at: now) {
            return "In progress · \(event.calendarTitle)"
        }
        return "\(day) at \(time)"
    }

    private func countdown(at now: Date) -> String {
        if event.isInProgress(at: now) { return "now" }
        return viewModel.countdownLabel(seconds: event.startDate.timeIntervalSince(now))
    }
}
