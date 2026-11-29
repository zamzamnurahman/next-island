import NexIslandCore
import SwiftUI

/// The island outline.
///
/// On a notched display the island is flush with the top edge of the screen, so
/// rounding the top corners would cut a visible notch of its own out of the
/// bezel. Only the bottom corners are rounded there.
public enum IslandSurfaceShape {

    public static func shape(radius: CGFloat, roundsTopCorners: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: roundsTopCorners ? radius : 0,
            bottomLeadingRadius: radius,
            bottomTrailingRadius: radius,
            topTrailingRadius: roundsTopCorners ? radius : 0,
            style: .continuous
        )
    }
}

/// Fill plus hairline border for the island background.
struct IslandSurface: View {
    let radius: CGFloat
    let roundsTopCorners: Bool
    let theme: IslandTheme

    var body: some View {
        let outline = IslandSurfaceShape.shape(radius: radius, roundsTopCorners: roundsTopCorners)
        outline
            .fill(theme.surfaceFill)
            .overlay {
                outline.stroke(theme.hairline, lineWidth: 1)
            }
    }
}
