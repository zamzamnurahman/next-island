import NexIslandCore
import NexIslandShell
import SwiftUI

/// Timer durations and cycle length.
struct PomodoroSettingsView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: PomodoroViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            IslandSectionHeader("Timer")

            HStack(spacing: 14) {
                durationMenu(
                    label: "Focus",
                    minutes: Int(viewModel.configuration.focusDuration / 60),
                    options: PomodoroConfiguration.selectableFocusMinutes,
                    onSelect: viewModel.setFocusMinutes
                )
                durationMenu(
                    label: "Short break",
                    minutes: Int(viewModel.configuration.shortBreakDuration / 60),
                    options: PomodoroConfiguration.selectableShortBreakMinutes,
                    onSelect: viewModel.setShortBreakMinutes
                )
                durationMenu(
                    label: "Long break",
                    minutes: Int(viewModel.configuration.longBreakDuration / 60),
                    options: PomodoroConfiguration.selectableLongBreakMinutes,
                    onSelect: viewModel.setLongBreakMinutes
                )
                intervalMenu
                Spacer(minLength: 0)
            }

            Toggle(isOn: Binding(
                get: { viewModel.configuration.autoAdvance },
                set: { viewModel.setAutoAdvance($0) }
            )) {
                Text("Start the next phase automatically")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
            .toggleStyle(.checkbox)

            Text("Changing a duration applies to the next interval; a running timer is left alone.")
                .font(.system(size: 9))
                .foregroundStyle(theme.textSecondary.opacity(0.8))
        }
    }

    private func durationMenu(
        label: String,
        minutes: Int,
        options: [Int],
        onSelect: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(theme.textSecondary)

            Menu {
                ForEach(options, id: \.self) { option in
                    Button("\(option) min") { onSelect(option) }
                }
            } label: {
                Text("\(minutes) min")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private var intervalMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Long break every")
                .font(.system(size: 9))
                .foregroundStyle(theme.textSecondary)

            Menu {
                ForEach([2, 3, 4, 5, 6], id: \.self) { count in
                    Button("\(count) sessions") { viewModel.setLongBreakInterval(count) }
                }
            } label: {
                Text("\(viewModel.configuration.longBreakInterval) sessions")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }
}
