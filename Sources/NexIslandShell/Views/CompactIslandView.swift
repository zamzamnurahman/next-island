import NexIslandCore
import SwiftUI

/// The resting state: a thin bar in the notch row.
///
/// On notched hardware the middle of this bar is behind the physical cut-out and
/// can never be seen, so content is laid out in the shoulders either side and
/// the notch width is reserved as empty space.
struct CompactIslandView: View {

    let viewModel: IslandViewModel

    var body: some View {
        Group {
            if viewModel.hasHardwareNotch {
                notchedLayout
            } else {
                pillLayout
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { viewModel.toggle() }
        .onHover { hovering in
            withAnimation(IslandAnimation.hover) { viewModel.isHovering = hovering }
        }
        .help("Click to open NexIsland")
    }

    // MARK: Layouts

    private var notchedLayout: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                clock
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)

            // The hardware notch. Nothing drawn here is visible.
            Color.clear
                .frame(width: viewModel.reservedNotchWidth)

            trailingAccessories
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
    }

    private var pillLayout: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.topthird.inset.filled")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(viewModel.theme.accent)

            clock

            Spacer(minLength: 0)

            expandChevron
        }
        .padding(.horizontal, 12)
    }

    // MARK: Pieces

    private var clock: some View {
        // A timeline schedule rather than a repeating timer: SwiftUI only wakes
        // the view when the minute actually turns.
        TimelineView(.everyMinute) { context in
            Text(context.date, format: .dateTime.hour().minute())
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(viewModel.theme.textPrimary)
        }
    }

    private var trailingAccessories: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            ForEach(viewModel.compactAccessories(), id: \.id) { accessory in
                accessory.view
            }
            expandChevron
        }
    }

    private var expandChevron: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(viewModel.theme.textSecondary)
            .opacity(viewModel.isHovering ? 1 : 0.35)
    }
}
