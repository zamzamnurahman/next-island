import CoreGraphics
import Foundation

/// An immutable, `Sendable` description of one display.
///
/// `NSScreen` is a live AppKit object bound to the main thread, which makes the
/// geometry maths that depends on it hard to test. Everything downstream of
/// discovery therefore works on a snapshot instead: `NexIslandNotch` takes the
/// snapshot, and every calculation here is pure.
public struct ScreenSnapshot: Equatable, Sendable, Identifiable {

    /// Stable-ish identifier: the `CGDirectDisplayID` when available.
    public let id: String

    /// Human readable display name, e.g. "Built-in Retina Display".
    public let displayName: String

    /// Full display frame in global Cocoa coordinates (origin bottom-left).
    public let frame: CGRect

    /// Frame minus menu bar and Dock, in global Cocoa coordinates.
    public let visibleFrame: CGRect

    /// `NSScreen.safeAreaInsets.top`. Greater than zero on notched displays.
    public let safeAreaTopInset: CGFloat

    /// Width of `NSScreen.auxiliaryTopLeftArea`, i.e. the usable menu bar strip
    /// to the left of the notch. `nil` on displays without a notch.
    public let auxiliaryTopLeftWidth: CGFloat?

    /// Width of `NSScreen.auxiliaryTopRightArea`. `nil` on displays without a notch.
    public let auxiliaryTopRightWidth: CGFloat?

    /// Whether this is the internal panel of the Mac.
    public let isBuiltIn: Bool

    /// Backing scale (2.0 on Retina).
    public let backingScaleFactor: CGFloat

    /// System menu bar thickness, used as the fallback anchor height.
    public let menuBarThickness: CGFloat

    public init(
        id: String,
        displayName: String,
        frame: CGRect,
        visibleFrame: CGRect,
        safeAreaTopInset: CGFloat,
        auxiliaryTopLeftWidth: CGFloat?,
        auxiliaryTopRightWidth: CGFloat?,
        isBuiltIn: Bool,
        backingScaleFactor: CGFloat,
        menuBarThickness: CGFloat
    ) {
        self.id = id
        self.displayName = displayName
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTopInset = safeAreaTopInset
        self.auxiliaryTopLeftWidth = auxiliaryTopLeftWidth
        self.auxiliaryTopRightWidth = auxiliaryTopRightWidth
        self.isBuiltIn = isBuiltIn
        self.backingScaleFactor = backingScaleFactor
        self.menuBarThickness = menuBarThickness
    }

    /// Point size of the display, e.g. 1512 x 982 on a 14" MacBook Pro.
    public var pointSize: CGSize { frame.size }
}
