import NexIslandCore
import NexIslandShell
import SwiftUI

/// One event in an agenda list.
struct AgendaRowView: View {

    @Environment(\.islandTheme) private var theme

    let event: CalendarEvent
    let timeLabel: String
    let showsDay: Bool
    let dayLabel: String
    let isInProgress: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Capsule()
                .fill(CalendarEventStyle.tint(for: event, fallback: theme.accent))
                .frame(width: 3)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(event.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    if isInProgress {
                        IslandTag(title: "Now", tint: theme.accent)
                    }
                }

                HStack(spacing: 5) {
                    if showsDay {
                        Text(dayLabel)
                    }
                    Text(timeLabel)
                    if let location = event.location, !location.isEmpty {
                        Text("· \(location)")
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 7)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(isInProgress ? 0.07 : 0.03))
        }
    }
}
