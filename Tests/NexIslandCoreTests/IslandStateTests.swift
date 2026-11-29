import XCTest
@testable import NexIslandCore

final class IslandStateTests: XCTestCase {

    func testToggleRoundTrips() {
        XCTAssertEqual(IslandState.compact.toggled, .expanded)
        XCTAssertEqual(IslandState.expanded.toggled, .compact)
        XCTAssertEqual(IslandState.compact.toggled.toggled, .compact)
    }

    func testIsExpanded() {
        XCTAssertFalse(IslandState.compact.isExpanded)
        XCTAssertTrue(IslandState.expanded.isExpanded)
    }

    func testPhaseOneShipsExactlyTwoStates() {
        XCTAssertEqual(IslandState.allCases, [.compact, .expanded])
    }
}
