import NexIslandCore
import NexIslandShell
import SwiftUI

/// The countdown, beside the notch.
///
/// This is the information the plan's Mini Activity mode exists for: a running
/// Pomodoro has to be visible without opening the dashboard.
struct PomodoroCompactAccessory: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: PomodoroViewModel

    var body: some View {
        Group {
            if viewModel.isRunning {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    content(at: context.date)
                }
            } else {
                content(at: Date())
            }
        }
    }

    private func content(at now: Date) -> some View {
        HStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(theme.textSecondary.opacity(0.25), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: viewModel.progress(at: now))
                    .stroke(
                        PomodoroPhaseStyle.tint(for: viewModel.phase, theme: theme),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 11, height: 11)

            Text(viewModel.remaining(at: now).countdownLabel)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
                .opacity(viewModel.isPaused ? 0.6 : 1)
        }
        .help("\(viewModel.statusLabel) — \(viewModel.remaining(at: now).minuteLabel) left")
    }
}
