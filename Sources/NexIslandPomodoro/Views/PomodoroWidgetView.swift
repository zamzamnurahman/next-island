import NexIslandCore
import NexIslandShell
import SwiftUI

/// The Pomodoro dashboard: ring, controls, cycle progress, today's focus.
struct PomodoroWidgetView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: PomodoroViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let errorMessage = viewModel.errorMessage {
                IslandErrorBanner(message: errorMessage) { viewModel.dismissError() }
            }

            HStack(alignment: .top, spacing: 18) {
                PomodoroRingView(viewModel: viewModel)

                VStack(alignment: .leading, spacing: 10) {
                    status
                    controls
                    cycle
                    stats
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if viewModel.isShowingSettings {
                Divider().overlay(theme.hairline)
                PomodoroSettingsView(viewModel: viewModel)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: Pieces

    private var status: some View {
        HStack(spacing: 6) {
            Image(systemName: viewModel.phase.systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PomodoroPhaseStyle.tint(for: viewModel.phase, theme: theme))

            Text(viewModel.statusLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            Spacer(minLength: 4)

            IslandChip(
                title: "Settings",
                systemImage: "slider.horizontal.3",
                isSelected: viewModel.isShowingSettings
            ) {
                withAnimation(IslandAnimation.content) {
                    viewModel.isShowingSettings.toggle()
                }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            Button(action: viewModel.toggleRunning) {
                HStack(spacing: 5) {
                    Image(systemName: viewModel.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(primaryActionTitle)
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    Capsule(style: .continuous)
                        .fill(PomodoroPhaseStyle.tint(for: viewModel.phase, theme: theme))
                }
            }
            .buttonStyle(.plain)

            IslandChip(title: "Skip", systemImage: "forward.end") {
                viewModel.skip()
            }

            IslandChip(title: "Reset", systemImage: "arrow.counterclockwise") {
                viewModel.reset()
            }
        }
    }

    private var primaryActionTitle: String {
        if viewModel.isRunning { return "Pause" }
        if viewModel.isPaused { return "Resume" }
        return "Start"
    }

    private var cycle: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(Array(viewModel.cycleMarkers.enumerated()), id: \.offset) { marker in
                    Circle()
                        .fill(marker.element ? theme.accent : theme.textSecondary.opacity(0.25))
                        .frame(width: 6, height: 6)
                }
            }

            Text(cycleLabel)
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private var cycleLabel: String {
        let remaining = viewModel.sessionsUntilLongBreak
        if viewModel.phase == .longBreak { return "Long break" }
        return remaining == 1
            ? "1 session until a long break"
            : "\(remaining) sessions until a long break"
    }

    private var stats: some View {
        IslandCard {
            HStack(spacing: 14) {
                statistic(
                    value: "\(viewModel.todayStats.focusSessions)",
                    label: viewModel.todayStats.focusSessions == 1 ? "session today" : "sessions today"
                )
                statistic(
                    value: viewModel.todayStats.focusTime.minuteLabel,
                    label: "focused"
                )
                statistic(
                    value: viewModel.todayStats.breakTime.minuteLabel,
                    label: "on breaks"
                )
                Spacer(minLength: 0)
            }
        }
    }

    private func statistic(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(theme.textSecondary)
        }
    }
}
