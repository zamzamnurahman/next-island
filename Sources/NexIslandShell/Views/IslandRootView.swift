import NexIslandCore
import SwiftUI

/// Root of the island's content.
///
/// Both states are always present and cross-faded rather than swapped, so the
/// surface can spring between sizes without SwiftUI tearing down and rebuilding
/// a subtree mid-animation. The island is pinned to the top of the hosting view
/// because the window above it is resized in two steps (see
/// `NotchWindowController`), and the top edge is the one that must never move.
public struct IslandRootView: View {

    private let viewModel: IslandViewModel

    public init(viewModel: IslandViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            island
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var island: some View {
        let size = viewModel.cardSize

        return ZStack(alignment: .top) {
            CompactIslandView(viewModel: viewModel)
                .opacity(viewModel.state.isExpanded ? 0 : 1)
                .allowsHitTesting(!viewModel.state.isExpanded)

            ExpandedIslandView(viewModel: viewModel)
                .opacity(viewModel.state.isExpanded ? 1 : 0)
                .allowsHitTesting(viewModel.state.isExpanded)
        }
        .frame(width: size.width, height: size.height)
        .background {
            IslandSurface(
                radius: viewModel.cornerRadius,
                roundsTopCorners: viewModel.roundsTopCorners,
                theme: viewModel.theme
            )
        }
        .clipShape(
            IslandSurfaceShape.shape(
                radius: viewModel.cornerRadius,
                roundsTopCorners: viewModel.roundsTopCorners
            )
        )
        .shadow(
            color: .black.opacity(viewModel.state.isExpanded ? 0.38 : 0),
            radius: 16,
            x: 0,
            y: 8
        )
        .animation(IslandAnimation.transition(to: viewModel.state), value: viewModel.state)
        .islandTheme(viewModel.theme)
        .modifier(SurfaceColorScheme(surface: viewModel.theme.surface))
    }
}

/// On the dark surface, system controls — menus, date pickers, toggles — must
/// render dark too, whatever the system appearance is, or they show up as
/// bright patches on a black island.
private struct SurfaceColorScheme: ViewModifier {
    let surface: IslandTheme.Surface

    func body(content: Content) -> some View {
        if surface == .dark {
            content.environment(\.colorScheme, .dark)
        } else {
            content
        }
    }
}
