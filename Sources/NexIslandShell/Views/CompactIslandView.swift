import NexIslandCore
import SwiftUI

/// The resting state: a thin bar in the notch row.
///
/// On notched hardware the middle of this bar is behind the physical cut-out and
/// can never be seen, so content sits in the shoulders either side, hugging the
/// notch so it reads as part of the island rather than as menu bar items.
///
/// No clock: the menu bar already shows the time a few centimetres away, and
/// the shoulders are better spent on what is live — a running timer, music, the
/// next meeting. With nothing live, the bar is simply a wider notch.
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { viewModel.toggle() }
        .onHover { hovering in
            withAnimation(IslandAnimation.hover) { viewModel.isHovering = hovering }
        }
        .help("NexIsland")
    }

    // MARK: Layouts

    /// First accessory on the left of the notch, the next on the right.
    private var notchedLayout: some View {
        let accessories = viewModel.compactAccessories()

        return HStack(spacing: 0) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                if let first = accessories.first { first.view }
            }
            .frame(maxWidth: .infinity)
            .padding(.trailing, 10)

            // The hardware notch. Nothing drawn here is visible.
            Color.clear
                .frame(width: viewModel.reservedNotchWidth)

            HStack(spacing: 8) {
                ForEach(accessories.dropFirst(), id: \.id) { $0.view }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.leading, 10)
        }
        .padding(.horizontal, 12)
    }

    private var pillLayout: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.topthird.inset.filled")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(viewModel.theme.accent)

            Spacer(minLength: 0)

            ForEach(viewModel.compactAccessories(), id: \.id) { $0.view }
        }
        .padding(.horizontal, 12)
    }
}
