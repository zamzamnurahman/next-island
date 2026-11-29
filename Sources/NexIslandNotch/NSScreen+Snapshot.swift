import AppKit
import CoreGraphics
import NexIslandCore

extension NSScreen {

    /// `CGDirectDisplayID` for this screen, when AppKit reports one.
    @MainActor
    var displayID: CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = deviceDescription[key] as? NSNumber else { return nil }
        return CGDirectDisplayID(number.uint32Value)
    }

    /// Captures everything the geometry layer needs, so the rest of the app can
    /// stay off AppKit's main-thread-bound objects.
    @MainActor
    func islandSnapshot() -> ScreenSnapshot {
        let identifier = displayID.map(String.init) ?? localizedName
        let builtIn = displayID.map { CGDisplayIsBuiltin($0) != 0 } ?? false

        return ScreenSnapshot(
            id: identifier,
            displayName: localizedName,
            frame: frame,
            visibleFrame: visibleFrame,
            safeAreaTopInset: safeAreaInsets.top,
            auxiliaryTopLeftWidth: auxiliaryTopLeftArea?.width,
            auxiliaryTopRightWidth: auxiliaryTopRightArea?.width,
            isBuiltIn: builtIn,
            backingScaleFactor: backingScaleFactor,
            menuBarThickness: NSStatusBar.system.thickness
        )
    }
}
