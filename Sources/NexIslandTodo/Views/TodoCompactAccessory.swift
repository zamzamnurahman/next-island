import NexIslandCore
import NexIslandShell
import SwiftUI

/// Today's workload, sized for the strip beside the notch: a progress ring and
/// the number of tasks still open.
struct TodoCompactAccessory: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: TodoViewModel

    var body: some View {
        let progress = viewModel.todayProgress

        HStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(theme.textSecondary.opacity(0.28), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: progress.fraction)
                    .stroke(
                        progress.open == 0 ? theme.accent : TodoPriorityStyle.tint(for: .medium),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 11, height: 11)

            Text(progress.open == 0 ? "clear" : "\(progress.open)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
        }
        .help(progress.open == 0 ? "No tasks left today" : "\(progress.open) tasks left today")
    }
}
