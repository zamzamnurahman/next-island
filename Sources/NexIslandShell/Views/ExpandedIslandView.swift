import NexIslandCore
import SwiftUI

/// The productivity dashboard.
///
/// Phase 1 ships the frame it lives in: a header, the resolved display geometry
/// (so detection can be verified on real hardware), and the region registered
/// modules will occupy. No feature placeholders — Todo, Calendar, Pomodoro and
/// Music arrive as real `IslandModule`s in Phases 2 and 3.
struct ExpandedIslandView: View {

    let viewModel: IslandViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(viewModel.theme.hairline)
            moduleRegion
            footer
        }
        .padding(.horizontal, 18)
        .padding(.top, viewModel.hasHardwareNotch ? 10 : 14)
        .padding(.bottom, 12)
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

    // MARK: Modules

    private var moduleRegion: some View {
        Group {
            if viewModel.modules.isEmpty {
                emptyModuleState
            } else {
                moduleGrid
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 12)
    }

    private var moduleGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 180), spacing: 12)],
            alignment: .leading,
            spacing: 12
        ) {
            ForEach(viewModel.modules.modules, id: \.id) { module in
                module.expandedContent()
            }
        }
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
