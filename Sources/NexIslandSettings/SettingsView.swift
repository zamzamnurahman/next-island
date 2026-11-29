import NexIslandCore
import SwiftUI

/// The settings window.
///
/// A standard grouped `Form` in system styling rather than the island's own
/// look: this is a macOS settings window and should behave like one —
/// keyboard navigation, VoiceOver and light/dark included.
public struct SettingsView: View {

    @Bindable private var viewModel: SettingsViewModel
    private let openLoginItems: () -> Void

    public init(viewModel: SettingsViewModel, openLoginItems: @escaping () -> Void) {
        self.viewModel = viewModel
        self.openLoginItems = openLoginItems
    }

    public var body: some View {
        Form {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            appearance
            dashboard
            shortcuts
            notifications
            general
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, idealWidth: 520, minHeight: 560)
        .onAppear { viewModel.refreshSystemState() }
    }

    // MARK: Sections

    private var appearance: some View {
        Section("Appearance") {
            Picker("Island", selection: binding(\.surface)) {
                Text("Dark").tag(IslandTheme.Surface.dark)
                Text("Match system").tag(IslandTheme.Surface.adaptive)
            }
            .pickerStyle(.segmented)

            Text("Dark blends into the bezel around the notch.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text("Accent")
                Spacer()
                ForEach(AccentChoice.allCases, id: \.self) { choice in
                    AccentSwatch(choice: choice, isSelected: viewModel.settings.accent == choice) {
                        viewModel.update { $0.accent = choice }
                    }
                }
            }
        }
    }

    private var dashboard: some View {
        Section {
            ForEach(viewModel.orderedModules) { module in
                HStack(spacing: 10) {
                    Image(systemName: module.systemImage)
                        .frame(width: 18)
                        .foregroundStyle(.secondary)

                    Toggle(module.title, isOn: Binding(
                        get: { viewModel.isVisible(module.id) },
                        set: { viewModel.setVisible(module.id, $0) }
                    ))
                    .disabled(viewModel.isVisible(module.id) && !viewModel.canHide(module.id))

                    Spacer()

                    Button { viewModel.move(module.id, by: -1) } label: { Image(systemName: "chevron.up") }
                        .buttonStyle(.borderless)
                        .disabled(!viewModel.canMove(module.id, by: -1))
                        .accessibilityLabel("Move \(module.title) up")

                    Button { viewModel.move(module.id, by: 1) } label: { Image(systemName: "chevron.down") }
                        .buttonStyle(.borderless)
                        .disabled(!viewModel.canMove(module.id, by: 1))
                        .accessibilityLabel("Move \(module.title) down")
                }
            }
        } header: {
            Text("Dashboard")
        } footer: {
            Text("Order sets the tabs; ⌘1–⌘9 jump to them. Hidden modules keep running and keep their data.")
        }
    }

    private var shortcuts: some View {
        Section {
            Toggle("Open when the pointer rests on the notch", isOn: binding(\.openOnHover))
            Picker("Show or hide the island", selection: binding(\.hotKey)) {
                ForEach(HotKeyPreset.allCases, id: \.self) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            if !viewModel.hotKeyRegistered {
                Label("That shortcut is already taken by another app. Pick a different one.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("Opening")
        } footer: {
            Text("A hover-opened island closes when the pointer leaves, unless you click inside it. The shortcut works from any app, with no Accessibility permission. In the open dashboard: ⌘1–⌘9 switch tabs, ⌘, opens settings, Esc collapses.")
        }
    }

    private var notifications: some View {
        Section("Notifications") {
            Toggle("Focus session alerts", isOn: binding(\.pomodoroAlerts))
            Toggle("Remind me before the next event", isOn: binding(\.calendarReminders))
            Picker("Remind me", selection: binding(\.reminderLeadMinutes)) {
                ForEach(IslandSettings.reminderLeadOptions, id: \.self) { minutes in
                    Text(minutes == 1 ? "1 minute before" : "\(minutes) minutes before").tag(minutes)
                }
            }
            .disabled(!viewModel.settings.calendarReminders)
        }
    }

    private var general: some View {
        Section("General") {
            switch viewModel.launchAtLogin {
            case .unavailable(let reason):
                LabeledContent("Launch at login") {
                    Text(reason).font(.caption).foregroundStyle(.secondary)
                }
            default:
                Toggle("Launch at login", isOn: Binding(
                    get: { viewModel.launchAtLogin.isOn },
                    set: { viewModel.setLaunchAtLogin($0) }
                ))
                if viewModel.launchAtLogin == .requiresApproval {
                    HStack {
                        Text("Approve NexIsland in Login Items to finish.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items", action: openLoginItems)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Restore Defaults", role: .destructive) { viewModel.resetToDefaults() }
            }
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<IslandSettings, Value>) -> Binding<Value> {
        Binding(
            get: { viewModel.settings[keyPath: keyPath] },
            set: { newValue in viewModel.update { $0[keyPath: keyPath] = newValue } }
        )
    }
}

private struct AccentSwatch: View {
    let choice: AccentChoice
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let c = choice.components
        Button(action: action) {
            Circle()
                .fill(Color(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: 1))
                .frame(width: 16, height: 16)
                .overlay {
                    Circle().stroke(Color.primary.opacity(isSelected ? 0.9 : 0), lineWidth: 2).padding(-3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(choice.title)
    }
}
