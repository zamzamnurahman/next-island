import CoreGraphics
import Foundation

/// Turns a `ScreenSnapshot` into a `NotchGeometry`.
///
/// Pure by design: every branch is reachable from a unit test without a display
/// attached. The notch width is derived the only way macOS exposes it — the
/// display width minus the two auxiliary menu bar areas that flank the cut-out.
public enum NotchGeometryResolver {

    public static func geometry(
        for screen: ScreenSnapshot,
        metrics: IslandMetrics = .default
    ) -> NotchGeometry {
        let menuBarHeight = resolvedMenuBarHeight(for: screen, metrics: metrics)

        if let notchRect = hardwareNotchRect(for: screen, metrics: metrics) {
            return NotchGeometry(
                screen: screen,
                anchor: .hardwareNotch,
                anchorRect: notchRect,
                topInset: 0,
                menuBarHeight: menuBarHeight
            )
        }

        return NotchGeometry(
            screen: screen,
            anchor: .syntheticAnchor,
            anchorRect: syntheticAnchorRect(for: screen, menuBarHeight: menuBarHeight, metrics: metrics),
            topInset: menuBarHeight,
            menuBarHeight: menuBarHeight
        )
    }

    /// Measures the physical notch, or returns `nil` when this display has none.
    static func hardwareNotchRect(
        for screen: ScreenSnapshot,
        metrics: IslandMetrics
    ) -> CGRect? {
        guard
            screen.safeAreaTopInset > 0,
            let left = screen.auxiliaryTopLeftWidth,
            let right = screen.auxiliaryTopRightWidth
        else { return nil }

        let notchWidth = screen.frame.width - left - right
        let notchHeight = screen.safeAreaTopInset

        guard
            notchWidth >= metrics.minimumDetectableNotchWidth,
            notchWidth < screen.frame.width,
            notchHeight > 0
        else { return nil }

        return CGRect(
            x: screen.frame.minX + left,
            y: screen.frame.maxY - notchHeight,
            width: notchWidth,
            height: notchHeight
        )
    }

    /// A centred pill just below the menu bar, for Macs without a notch.
    static func syntheticAnchorRect(
        for screen: ScreenSnapshot,
        menuBarHeight: CGFloat,
        metrics: IslandMetrics
    ) -> CGRect {
        let width = min(metrics.syntheticAnchorWidth, screen.frame.width)
        let height = metrics.syntheticAnchorHeight
        return CGRect(
            x: screen.frame.midX - width / 2,
            y: screen.frame.maxY - menuBarHeight - height,
            width: width,
            height: height
        )
    }

    static func resolvedMenuBarHeight(for screen: ScreenSnapshot, metrics: IslandMetrics) -> CGFloat {
        let candidates = [screen.safeAreaTopInset, screen.menuBarThickness]
        return max(candidates.max() ?? 0, metrics.minimumMenuBarHeight)
    }
}
