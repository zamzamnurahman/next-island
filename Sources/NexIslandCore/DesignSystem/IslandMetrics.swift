import CoreGraphics
import Foundation

/// Every tunable dimension in one value type.
///
/// Phase 4 (Customization) persists a modified copy of this; until then the
/// defaults are the single source of truth for both window and content layout.
public struct IslandMetrics: Equatable, Sendable {

    // MARK: Compact

    /// Readable strip either side of the physical notch.
    public var compactShoulderWidth: CGFloat = 116

    /// Floor for the compact height, in case a display reports an unusually
    /// short menu bar.
    public var minimumCompactHeight: CGFloat = 26

    // MARK: Expanded

    public var expandedWidth: CGFloat = 700
    public var expandedHeight: CGFloat = 360

    // MARK: Fallback (Macs without a notch)

    public var syntheticAnchorWidth: CGFloat = 220
    public var syntheticAnchorHeight: CGFloat = 30

    // MARK: Detection

    /// Below this width a measured gap is treated as rounding noise, not a notch.
    public var minimumDetectableNotchWidth: CGFloat = 40

    /// Floor for the menu bar height used in layout maths.
    public var minimumMenuBarHeight: CGFloat = 24

    // MARK: Behaviour

    public var screenEdgeMargin: CGFloat = 12

    /// Corner radius of the expanded card.
    public var expandedCornerRadius: CGFloat = 22

    /// Corner radius of the compact bar.
    public var compactCornerRadius: CGFloat = 12

    /// How long the collapse animation runs before the window is shrunk back.
    /// Must stay in step with `IslandAnimation.collapse`.
    public var collapseAnimationDuration: Double = 0.34

    /// Bring NexIsland to the front when expanding.
    ///
    /// `false` by default: the panel is a non-activating panel, so it takes
    /// keyboard focus without stealing the foreground app's activation.
    public var activatesAppOnExpand: Bool = false

    public static let `default` = IslandMetrics()

    public init() {}
}
