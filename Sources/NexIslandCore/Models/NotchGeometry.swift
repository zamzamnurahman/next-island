import CoreGraphics
import Foundation

/// Where the island should live on a given display, and why.
public struct NotchGeometry: Equatable, Sendable {

    public enum Anchor: String, Sendable {
        /// A real hardware notch was measured on this display.
        case hardwareNotch
        /// No notch: a synthetic anchor was placed below the menu bar.
        case syntheticAnchor
    }

    /// The display this geometry describes.
    public let screen: ScreenSnapshot

    /// How the anchor was derived.
    public let anchor: Anchor

    /// The anchor area in global Cocoa coordinates.
    ///
    /// For `hardwareNotch` this is the physical notch cut-out: nothing drawn
    /// inside it is visible, so the compact layout reserves it as dead space.
    /// For `syntheticAnchor` it is the pill area the island occupies instead.
    public let anchorRect: CGRect

    /// How far below the top edge of the display the island's own top edge sits.
    ///
    /// `0` on notched displays (the island occupies the notch row itself), and
    /// `menuBarHeight` otherwise, so the real menu bar stays clickable.
    public let topInset: CGFloat

    /// Effective menu bar height for this display.
    public let menuBarHeight: CGFloat

    public init(
        screen: ScreenSnapshot,
        anchor: Anchor,
        anchorRect: CGRect,
        topInset: CGFloat,
        menuBarHeight: CGFloat
    ) {
        self.screen = screen
        self.anchor = anchor
        self.anchorRect = anchorRect
        self.topInset = topInset
        self.menuBarHeight = menuBarHeight
    }

    public var hasHardwareNotch: Bool { anchor == .hardwareNotch }

    /// Size of the physical notch, or `.zero` when there is none.
    public var notchSize: CGSize { hasHardwareNotch ? anchorRect.size : .zero }

    /// Horizontal centre the island aligns to, in global Cocoa coordinates.
    public var anchorCenterX: CGFloat { anchorRect.midX }

    /// A short human readable summary, surfaced in the expanded dashboard so
    /// detection can be verified on real hardware.
    public var diagnosticSummary: String {
        let size = screen.pointSize
        let resolution = "\(Int(size.width))×\(Int(size.height)) @\(Int(screen.backingScaleFactor))x"
        switch anchor {
        case .hardwareNotch:
            let notch = "\(Int(anchorRect.width))×\(Int(anchorRect.height))"
            return "\(screen.displayName) · \(resolution) · notch \(notch)"
        case .syntheticAnchor:
            return "\(screen.displayName) · \(resolution) · no notch (fallback anchor)"
        }
    }
}
