import CoreGraphics
import XCTest
@testable import NexIslandCore

final class NotchGeometryResolverTests: XCTestCase {

    func testMeasuresHardwareNotchFromAuxiliaryAreas() {
        let geometry = NotchGeometryResolver.geometry(for: Fixtures.notchedMacBook())

        XCTAssertEqual(geometry.anchor, .hardwareNotch)
        XCTAssertTrue(geometry.hasHardwareNotch)
        XCTAssertEqual(geometry.anchorRect.width, 160, accuracy: 0.001)
        XCTAssertEqual(geometry.anchorRect.height, 38, accuracy: 0.001)
        XCTAssertEqual(geometry.notchSize, CGSize(width: 160, height: 38))
    }

    func testNotchIsCentredAndFlushWithTopOfDisplay() {
        let screen = Fixtures.notchedMacBook()
        let geometry = NotchGeometryResolver.geometry(for: screen)

        XCTAssertEqual(geometry.anchorRect.midX, screen.frame.midX, accuracy: 0.001)
        XCTAssertEqual(geometry.anchorRect.maxY, screen.frame.maxY, accuracy: 0.001)
        XCTAssertEqual(geometry.topInset, 0, accuracy: 0.001)
    }

    func testNotchGeometryRespectsDisplayOrigin() {
        let screen = Fixtures.notchedMacBook(origin: CGPoint(x: -1512, y: 120))
        let geometry = NotchGeometryResolver.geometry(for: screen)

        XCTAssertEqual(geometry.anchorRect.midX, screen.frame.midX, accuracy: 0.001)
        XCTAssertEqual(geometry.anchorRect.maxY, screen.frame.maxY, accuracy: 0.001)
    }

    func testExternalDisplayFallsBackToSyntheticAnchorBelowMenuBar() {
        let screen = Fixtures.externalDisplay()
        let metrics = IslandMetrics.default
        let geometry = NotchGeometryResolver.geometry(for: screen, metrics: metrics)

        XCTAssertEqual(geometry.anchor, .syntheticAnchor)
        XCTAssertFalse(geometry.hasHardwareNotch)
        XCTAssertEqual(geometry.notchSize, .zero)
        XCTAssertEqual(geometry.topInset, geometry.menuBarHeight, accuracy: 0.001)
        // The real menu bar must stay clickable, so the anchor starts below it.
        XCTAssertEqual(
            geometry.anchorRect.maxY,
            screen.frame.maxY - geometry.menuBarHeight,
            accuracy: 0.001
        )
        XCTAssertEqual(geometry.anchorRect.width, metrics.syntheticAnchorWidth, accuracy: 0.001)
    }

    func testNotchlessBuiltInDisplayAlsoFallsBack() {
        let geometry = NotchGeometryResolver.geometry(for: Fixtures.notchlessMacBook())
        XCTAssertEqual(geometry.anchor, .syntheticAnchor)
    }

    func testImplausiblyNarrowGapIsNotTreatedAsANotch() {
        // Auxiliary areas that almost fill the display: a rounding artefact,
        // not a notch.
        let screen = Fixtures.notchedMacBook(notchWidth: 4)
        let geometry = NotchGeometryResolver.geometry(for: screen)
        XCTAssertEqual(geometry.anchor, .syntheticAnchor)
    }

    func testSafeAreaWithoutAuxiliaryAreasFallsBack() {
        let base = Fixtures.notchedMacBook()
        let screen = ScreenSnapshot(
            id: base.id,
            displayName: base.displayName,
            frame: base.frame,
            visibleFrame: base.visibleFrame,
            safeAreaTopInset: base.safeAreaTopInset,
            auxiliaryTopLeftWidth: nil,
            auxiliaryTopRightWidth: nil,
            isBuiltIn: true,
            backingScaleFactor: 2,
            menuBarThickness: 24
        )

        XCTAssertEqual(NotchGeometryResolver.geometry(for: screen).anchor, .syntheticAnchor)
    }

    func testMenuBarHeightNeverFallsBelowTheFloor() {
        var metrics = IslandMetrics.default
        metrics.minimumMenuBarHeight = 30

        let screen = Fixtures.externalDisplay()
        let geometry = NotchGeometryResolver.geometry(for: screen, metrics: metrics)

        XCTAssertEqual(geometry.menuBarHeight, 30, accuracy: 0.001)
    }

    func testDiagnosticSummaryDistinguishesNotchedAndFallbackDisplays() {
        let notched = NotchGeometryResolver.geometry(for: Fixtures.notchedMacBook())
        XCTAssertTrue(notched.diagnosticSummary.contains("notch 160×38"))

        let external = NotchGeometryResolver.geometry(for: Fixtures.externalDisplay())
        XCTAssertTrue(external.diagnosticSummary.contains("no notch"))
    }
}
