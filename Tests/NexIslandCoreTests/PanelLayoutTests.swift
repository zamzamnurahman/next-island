import CoreGraphics
import XCTest
@testable import NexIslandCore

final class PanelLayoutTests: XCTestCase {

    private let metrics = IslandMetrics.default

    private var notchedGeometry: NotchGeometry {
        NotchGeometryResolver.geometry(for: Fixtures.notchedMacBook(), metrics: metrics)
    }

    private var fallbackGeometry: NotchGeometry {
        NotchGeometryResolver.geometry(for: Fixtures.externalDisplay(), metrics: metrics)
    }

    // MARK: Compact

    func testCompactBarSpansTheNotchPlusAShoulderOnEachSide() {
        let size = PanelLayout.panelSize(for: .compact, geometry: notchedGeometry, metrics: metrics)
        XCTAssertEqual(size.width, 160 + metrics.compactShoulderWidth * 2, accuracy: 0.001)
    }

    func testCompactBarMatchesTheMenuBarHeightOnNotchedDisplays() {
        let geometry = notchedGeometry
        let size = PanelLayout.panelSize(for: .compact, geometry: geometry, metrics: metrics)
        XCTAssertEqual(size.height, geometry.menuBarHeight, accuracy: 0.001)
    }

    func testCompactFrameIsFlushWithTheTopEdgeOnNotchedDisplays() {
        let geometry = notchedGeometry
        let frame = PanelLayout.panelFrame(for: .compact, geometry: geometry, metrics: metrics)
        XCTAssertEqual(frame.maxY, geometry.screen.frame.maxY, accuracy: 1)
    }

    func testCompactFrameIsCentredOnTheNotch() {
        let geometry = notchedGeometry
        let frame = PanelLayout.panelFrame(for: .compact, geometry: geometry, metrics: metrics)
        XCTAssertEqual(frame.midX, geometry.anchorCenterX, accuracy: 1)
    }

    func testReservedNotchWidthIsOnlyNonZeroOnNotchedDisplays() {
        XCTAssertEqual(PanelLayout.reservedNotchWidth(for: notchedGeometry), 160, accuracy: 0.001)
        XCTAssertEqual(PanelLayout.reservedNotchWidth(for: fallbackGeometry), 0, accuracy: 0.001)
    }

    // MARK: Expanded

    func testExpandedUsesTheConfiguredSize() {
        let size = PanelLayout.panelSize(for: .expanded, geometry: notchedGeometry, metrics: metrics)
        XCTAssertEqual(size.width, metrics.expandedWidth, accuracy: 0.001)
        XCTAssertEqual(size.height, metrics.expandedHeight, accuracy: 0.001)
    }

    func testExpandedGrowsDownwardFromTheSameTopEdge() {
        let geometry = notchedGeometry
        let compact = PanelLayout.panelFrame(for: .compact, geometry: geometry, metrics: metrics)
        let expanded = PanelLayout.panelFrame(for: .expanded, geometry: geometry, metrics: metrics)

        // The top edge must not move between states: it is the anchor the
        // two-step window resize relies on.
        XCTAssertEqual(compact.maxY, expanded.maxY, accuracy: 1)
        XCTAssertLessThan(expanded.minY, compact.minY)
        XCTAssertEqual(compact.midX, expanded.midX, accuracy: 1)
    }

    func testExpandedIsClampedToNarrowDisplays() {
        var narrow = metrics
        narrow.expandedWidth = 4000

        let frame = PanelLayout.panelFrame(for: .expanded, geometry: notchedGeometry, metrics: narrow)
        let screen = notchedGeometry.screen.frame

        XCTAssertLessThanOrEqual(frame.width, screen.width - narrow.screenEdgeMargin * 2)
        XCTAssertGreaterThanOrEqual(frame.minX, screen.minX)
        XCTAssertLessThanOrEqual(frame.maxX, screen.maxX)
    }

    func testExpandedHeightIsClampedToTheDisplay() {
        var tall = metrics
        tall.expandedHeight = 10_000

        let geometry = notchedGeometry
        let frame = PanelLayout.panelFrame(for: .expanded, geometry: geometry, metrics: tall)

        XCTAssertGreaterThanOrEqual(frame.minY, geometry.screen.frame.minY)
    }

    // MARK: Fallback displays

    func testFallbackIslandSitsBelowTheMenuBar() {
        let geometry = fallbackGeometry
        let compact = PanelLayout.panelFrame(for: .compact, geometry: geometry, metrics: metrics)
        let expanded = PanelLayout.panelFrame(for: .expanded, geometry: geometry, metrics: metrics)

        XCTAssertEqual(
            compact.maxY,
            geometry.screen.frame.maxY - geometry.menuBarHeight,
            accuracy: 1
        )
        XCTAssertEqual(compact.maxY, expanded.maxY, accuracy: 1)
    }

    func testFallbackIslandIsCentredOnTheDisplay() {
        let geometry = fallbackGeometry
        let frame = PanelLayout.panelFrame(for: .compact, geometry: geometry, metrics: metrics)
        XCTAssertEqual(frame.midX, geometry.screen.frame.midX, accuracy: 1)
    }

    func testFramesAreIntegralToAvoidBlurryRendering() {
        for state in IslandState.allCases {
            let frame = PanelLayout.panelFrame(for: state, geometry: notchedGeometry, metrics: metrics)
            XCTAssertEqual(frame.origin.x, frame.origin.x.rounded(), accuracy: 0.0001)
            XCTAssertEqual(frame.origin.y, frame.origin.y.rounded(), accuracy: 0.0001)
            XCTAssertEqual(frame.width, frame.width.rounded(), accuracy: 0.0001)
            XCTAssertEqual(frame.height, frame.height.rounded(), accuracy: 0.0001)
        }
    }
}
