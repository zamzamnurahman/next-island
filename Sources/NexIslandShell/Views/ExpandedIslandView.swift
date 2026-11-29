import NexIslandCore
import SwiftUI

/// The productivity dashboard.
///
/// The shell owns the chrome — brand, clock, tab bar, window controls, footer —
/// and nothing else. The body of the dashboard is whatever the selected module
/// renders, which is why adding a feature needs no change in this file.
struct ExpandedIslandView: View {

    let viewModel: IslandViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if viewModel.visibleModules.count > 1 {
                ModuleTabBar(viewModel: viewModel)
                    .padding(.bottom, 10)
            }

            Divider().overlay(viewModel.theme.hairline)

            moduleRegion

            footer
        }
        .padding(.horizontal, 18)
        .padding(.top, viewModel.hasHardwareNotch ? 10 : 14)
        .padding(.bottom, 12)
        .background { keyboardShortcuts }
    }

    // MARK: Keyboard

    /// ⌘1–⌘9 jump to a tab, ⌘, opens settings. Invisible buttons are how
    /// SwiftUI attaches shortcuts to a view that has no menu bar of its own.
    private var keyboardShortcuts: some View {
        ZStack {
            ForEach(Array(viewModel.visibleModules.prefix(9).enumerated()), id: \.offset) { index, module in
                Button("") {
                    withAnimation(IslandAnimation.content) { viewModel.selectModule(id: module.id) }
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
            Button("") { viewModel.onOpenSettings?() }
                .keyboardShortcut(",", modifiers: .command)
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Image(systemName: "rectangle.topthird.inset.filled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(viewModel.theme.accent)

                    Text("NexIsland")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(viewModel.theme.textPrimary)
                }

                liveClock
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                IslandIconButton(
                    systemImage: "gearshape",
                    help: "Settings (⌘,)",
                    theme: viewModel.theme
                ) {
                    viewModel.onOpenSettings?()
                }

                IslandIconButton(
                    systemImage: "arrow.clockwise",
                    help: "Re-detect display",
                    theme: viewModel.theme
                ) {
                    viewModel.onRedetectDisplay?()
                }

                IslandIconButton(
                    systemImage: "chevron.up",
                    help: "Collapse (Esc)",
                    theme: viewModel.theme
                ) {
                    viewModel.collapse()
                }

                IslandIconButton(
                    systemImage: "power",
                    help: "Quit NexIsland",
                    theme: viewModel.theme
                ) {
                    viewModel.onQuit?()
                }
            }
        }
        .padding(.bottom, 12)
    }

    private var liveClock: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute().second())
                .font(.system(size: 11, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(viewModel.theme.textSecondary)
        }
    }

    // MARK: Module content

    private var moduleRegion: some View {
        Group {
            if let module = viewModel.selectedModule {
                module.expandedContent()
                    .id(module.id)
            } else {
                emptyModuleState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 12)
    }

    private var emptyModuleState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dashboard")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(viewModel.theme.textSecondary)
                .textCase(.uppercase)
                .kerning(0.6)

            Text("No modules registered. Register an IslandModule to add a widget here.")
                .font(.system(size: 12))
                .foregroundStyle(viewModel.theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Image(systemName: viewModel.hasHardwareNotch ? "macbook" : "display")
                .font(.system(size: 10, weight: .medium))
            Text(viewModel.displaySummary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text("Esc to collapse")
        }
        .font(.system(size: 10))
        .foregroundStyle(viewModel.theme.textSecondary)
        .padding(.top, 10)
    }
}

/// Tab strip across the registered modules.
private struct ModuleTabBar: View {

    let viewModel: IslandViewModel

    var body: some View {
        HStack(spacing: 6) {
            // Past five tabs the labels no longer fit beside each other at a
            // readable size, so the bar goes icon-only; titles move to help.
            let compact = viewModel.visibleModules.count > 5
            ForEach(viewModel.visibleModules, id: \.id) { module in
                ModuleTab(
                    title: module.title,
                    systemImage: module.systemImage,
                    isSelected: viewModel.selectedModule?.id == module.id,
                    showsTitle: !compact || viewModel.selectedModule?.id == module.id,
                    theme: viewModel.theme
                ) {
                    withAnimation(IslandAnimation.content) {
                        viewModel.selectModule(id: module.id)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ModuleTab: View {

    let title: String
    let systemImage: String
    let isSelected: Bool
    var showsTitle: Bool = true
    let theme: IslandTheme
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
                if showsTitle {
                    Text(title)
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background {
                Capsule(style: .continuous)
                    .fill(theme.fill(isSelected ? 0.14 : (isHovering ? 0.07 : 0)))
            }
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .onHover { hovering in
            withAnimation(IslandAnimation.hover) { isHovering = hovering }
        }
    }
}
