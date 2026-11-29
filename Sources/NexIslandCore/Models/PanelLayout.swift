import CoreGraphics
import Foundation

/// Size and position of the island for a given state.
///
/// Used by two layers that must agree exactly: `NexIslandWindow` sets the
/// `NSPanel` frame from it, and `NexIslandShell` sizes the SwiftUI card from it.
/// Keeping the maths in one pure place is what keeps the window and its content
/// from drifting apart during animation.
public enum PanelLayout {

    /// The size of the island surface itself.
    public static func panelSize(
        for state: IslandState,
        geometry: NotchGeometry,
        metrics: IslandMetrics = .default
    ) -> CGSize {
        let availableWidth = max(geometry.screen.frame.width - metrics.screenEdgeMargin * 2, 1)

        switch state {
        case .compact:
            switch geometry.anchor {
            case .hardwareNotch:
                // The hardware notch is dead space, so the bar spans it plus a
                // readable shoulder on each side.
                let width = geometry.anchorRect.width + metrics.compactShoulderWidth * 2
                let height = max(geometry.menuBarHeight, metrics.minimumCompactHeight)
                return CGSize(width: min(width, availableWidth), height: height)

            case .syntheticAnchor:
                return CGSize(
                    width: min(geometry.anchorRect.width, availableWidth),
                    height: max(geometry.anchorRect.height, metrics.minimumCompactHeight)
                )
            }

        case .expanded:
            let maxHeight = max(geometry.screen.frame.height - geometry.topInset - metrics.screenEdgeMargin, 1)
            return CGSize(
                width: min(metrics.expandedWidth, availableWidth),
                height: min(metrics.expandedHeight, maxHeight)
            )
        }
    }

    /// The island frame in global Cocoa coordinates (origin bottom-left),
    /// horizontally centred on the anchor and clamped inside the display.
    public static func panelFrame(
        for state: IslandState,
        geometry: NotchGeometry,
        metrics: IslandMetrics = .default
    ) -> CGRect {
        let size = panelSize(for: state, geometry: geometry, metrics: metrics)
        let screenFrame = geometry.screen.frame

        var originX = geometry.anchorCenterX - size.width / 2
        let minX = screenFrame.minX + metrics.screenEdgeMargin
        let maxX = screenFrame.maxX - metrics.screenEdgeMargin - size.width
        if maxX >= minX {
            originX = min(max(originX, minX), maxX)
        } else {
            // Island is wider than the display minus margins: centre it instead.
            originX = screenFrame.midX - size.width / 2
        }

        let originY = screenFrame.maxY - geometry.topInset - size.height

        return CGRect(
            x: originX.rounded(),
            y: originY.rounded(),
            width: size.width.rounded(),
            height: size.height.rounded()
        )
    }

    /// Width the compact layout must leave empty for the physical notch.
    public static func reservedNotchWidth(for geometry: NotchGeometry) -> CGFloat {
        geometry.hasHardwareNotch ? geometry.anchorRect.width : 0
    }
}
