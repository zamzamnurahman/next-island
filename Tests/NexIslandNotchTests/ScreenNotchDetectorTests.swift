import AppKit
import NexIslandCore
import XCTest
@testable import NexIslandNotch

/// These touch real `NSScreen` state, so they are skipped on a headless machine.
final class ScreenNotchDetectorTests: XCTestCase {

    @MainActor
    func testSnapshotsEveryAttachedDisplay() throws {
        try XCTSkipIf(NSScreen.screens.isEmpty, "No displays attached")

        let detector = ScreenNotchDetector()
        let geometries = detector.allGeometries()

        XCTAssertEqual(geometries.count, NSScreen.screens.count)
        for geometry in geometries {
            XCTAssertGreaterThan(geometry.screen.frame.width, 0)
            XCTAssertGreaterThan(geometry.menuBarHeight, 0)
        }
    }

    @MainActor
    func testCurrentGeometryIsOneOfTheAttachedDisplays() throws {
        try XCTSkipIf(NSScreen.screens.isEmpty, "No displays attached")

        let detector = ScreenNotchDetector()
        let current = try XCTUnwrap(detector.currentGeometry())
        let identifiers = detector.allGeometries().map(\.screen.id)

        XCTAssertTrue(identifiers.contains(current.screen.id))
    }

    @MainActor
    func testSnapshotRoundTripsThroughTheResolver() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let snapshot = screen.islandSnapshot()
        let geometry = NotchGeometryResolver.geometry(for: snapshot)

        XCTAssertEqual(geometry.screen.frame, screen.frame)
        // A display reporting a top safe area must resolve to a hardware notch.
        if snapshot.safeAreaTopInset > 0,
           snapshot.auxiliaryTopLeftWidth != nil,
           snapshot.auxiliaryTopRightWidth != nil {
            XCTAssertEqual(geometry.anchor, .hardwareNotch)
        }
    }
}
