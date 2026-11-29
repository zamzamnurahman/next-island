import NexIslandCore
import NexIslandShell
import SwiftUI

/// Countdown to the next event, sized for the strip beside the notch.
struct CalendarCompactAccessory: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: CalendarViewModel
    let event: CalendarEvent

    var body: some View {
        // One-minute cadence: the compact bar does not need a seconds ticker,
        // and this one is on screen all day.
        TimelineView(.everyMinute) { context in
            HStack(spacing: 4) {
                Circle()
                    .fill(CalendarEventStyle.tint(for: event, fallback: theme.accent))
                    .frame(width: 5, height: 5)

                Text(label(at: context.date))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }
            .help("\(event.title) — \(viewModel.timeLabel(for: event))")
        }
    }

    private func label(at now: Date) -> String {
        if event.isInProgress(at: now) { return "now" }
        return viewModel.countdownLabel(seconds: event.startDate.timeIntervalSince(now))
    }
}
