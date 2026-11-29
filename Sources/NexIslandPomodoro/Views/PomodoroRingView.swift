import NexIslandCore
import NexIslandShell
import SwiftUI

/// Progress ring with the countdown in the middle.
struct PomodoroRingView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: PomodoroViewModel

    private let diameter: CGFloat = 112

    var body: some View {
        // Ticking only while the clock is running: a paused or idle timer has
        // nothing to redraw, and this view sits in a background app all day.
        Group {
            if viewModel.isRunning {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    ring(at: context.date)
                }
            } else {
                ring(at: Date())
            }
        }
        .frame(width: diameter, height: diameter)
    }

    private func ring(at now: Date) -> some View {
        ZStack {
            Circle()
                .stroke(theme.textSecondary.opacity(0.18), lineWidth: 7)

            Circle()
                .trim(from: 0, to: viewModel.progress(at: now))
                .stroke(
                    PomodoroPhaseStyle.tint(for: viewModel.phase, theme: theme),
                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 1) {
                Text(viewModel.remaining(at: now).countdownLabel)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)

                Text(viewModel.phase.title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .opacity(viewModel.isPaused ? 0.65 : 1)
    }
}

/// Colour per phase: focus reads as work, breaks read as rest.
enum PomodoroPhaseStyle {
    static func tint(for phase: PomodoroPhase, theme: IslandTheme) -> Color {
        switch phase {
        case .focus: theme.accent
        case .shortBreak: Color(red: 0.49, green: 0.85, blue: 0.62)
        case .longBreak: Color(red: 0.72, green: 0.65, blue: 0.98)
        }
    }
}
