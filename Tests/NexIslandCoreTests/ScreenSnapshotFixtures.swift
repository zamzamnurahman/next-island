import CoreGraphics
import Foundation
@testable import NexIslandCore

/// Synthetic displays, so geometry can be verified without the hardware.
enum Fixtures {

    /// 14" MacBook Pro at its default scaled resolution: 1512 × 982 points,
    /// a 38pt menu bar row and a notch roughly 160pt wide.
    static func notchedMacBook(
        width: CGFloat = 1512,
        height: CGFloat = 982,
        notchWidth: CGFloat = 160,
        notchHeight: CGFloat = 38,
        origin: CGPoint = .zero
    ) -> ScreenSnapshot {
        let shoulder = (width - notchWidth) / 2
        return ScreenSnapshot(
            id: "1",
            displayName: "Built-in Retina Display",
            frame: CGRect(origin: origin, size: CGSize(width: width, height: height)),
            visibleFrame: CGRect(
                x: origin.x,
                y: origin.y,
                width: width,
                height: height - notchHeight
            ),
            safeAreaTopInset: notchHeight,
            auxiliaryTopLeftWidth: shoulder,
            auxiliaryTopRightWidth: shoulder,
            isBuiltIn: true,
            backingScaleFactor: 2,
            menuBarThickness: 24
        )
    }

    /// An external display: no notch, no safe area inset, no auxiliary areas.
    static func externalDisplay(
        width: CGFloat = 2560,
        height: CGFloat = 1440,
        origin: CGPoint = CGPoint(x: 1512, y: 0)
    ) -> ScreenSnapshot {
        ScreenSnapshot(
            id: "2",
            displayName: "Studio Display",
            frame: CGRect(origin: origin, size: CGSize(width: width, height: height)),
            visibleFrame: CGRect(x: origin.x, y: origin.y, width: width, height: height - 24),
            safeAreaTopInset: 0,
            auxiliaryTopLeftWidth: nil,
            auxiliaryTopRightWidth: nil,
            isBuiltIn: false,
            backingScaleFactor: 2,
            menuBarThickness: 24
        )
    }

    /// A non-notched built-in panel, e.g. an older MacBook Air.
    static func notchlessMacBook() -> ScreenSnapshot {
        ScreenSnapshot(
            id: "3",
            displayName: "Color LCD",
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 876),
            safeAreaTopInset: 0,
            auxiliaryTopLeftWidth: nil,
            auxiliaryTopRightWidth: nil,
            isBuiltIn: true,
            backingScaleFactor: 2,
            menuBarThickness: 24
        )
    }
}
