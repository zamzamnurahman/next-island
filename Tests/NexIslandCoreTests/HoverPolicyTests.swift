import XCTest
@testable import NexIslandCore

final class HoverPolicyTests: XCTestCase {

    func testRestingOnTheNotchOpensAfterADwell() {
        var policy = HoverPolicy(openDelay: 0.15)
        XCTAssertEqual(policy.pointerEntered(state: .compact), .scheduleExpand(after: 0.15))
    }

    func testPassingThroughOpensNothing() {
        var policy = HoverPolicy()
        _ = policy.pointerEntered(state: .compact)
        XCTAssertEqual(policy.pointerExited(state: .compact), .cancelPending)
    }

    func testAHoverOpenedIslandClosesWhenThePointerLeaves() {
        var policy = HoverPolicy(closeDelay: 0.4)
        policy.didExpand(byHover: true)
        XCTAssertEqual(policy.pointerExited(state: .expanded), .scheduleCollapse(after: 0.4))
    }

    func testComingBackInsideTheGracePeriodKeepsItOpen() {
        var policy = HoverPolicy()
        policy.didExpand(byHover: true)
        _ = policy.pointerExited(state: .expanded)
        XCTAssertEqual(policy.pointerEntered(state: .expanded), .cancelPending)
    }

    func testOnceUsedItStaysOpenWhenThePointerDrifts() {
        var policy = HoverPolicy()
        policy.didExpand(byHover: true)
        policy.userEngaged()
        XCTAssertEqual(policy.pointerExited(state: .expanded), .none,
                       "Typing a task while the pointer wanders must not close the island")
    }

    func testAClickOpenedIslandNeverClosesOnLeave() {
        var policy = HoverPolicy()
        policy.didExpand(byHover: false)
        XCTAssertEqual(policy.pointerExited(state: .expanded), .none)
    }

    func testClosingUnderThePointerDoesNotReopenUntilItLeaves() {
        var policy = HoverPolicy()
        policy.didExpand(byHover: false)
        policy.didCollapse(pointerInside: true)  // Escape, with the pointer still there
        XCTAssertEqual(policy.pointerEntered(state: .compact), .none)

        _ = policy.pointerExited(state: .compact)
        XCTAssertEqual(policy.pointerEntered(state: .compact), .scheduleExpand(after: policy.openDelay))
    }

    func testAFreshExpansionForgetsEarlierEngagement() {
        var policy = HoverPolicy()
        policy.didExpand(byHover: true)
        policy.userEngaged()
        policy.didCollapse(pointerInside: false)
        policy.didExpand(byHover: true)
        XCTAssertEqual(policy.pointerExited(state: .expanded), .scheduleCollapse(after: policy.closeDelay))
    }

    func testDisabledHoverDoesNothing() {
        var policy = HoverPolicy(isEnabled: false)
        XCTAssertEqual(policy.pointerEntered(state: .compact), .none)
        policy.didExpand(byHover: true)
        XCTAssertEqual(policy.pointerExited(state: .expanded), .none)
    }

    func testHoverIsOnByDefaultAndSurvivesOlderSettings() throws {
        XCTAssertTrue(IslandSettings.default.openOnHover)
        let older = try JSONDecoder().decode(IslandSettings.self, from: Data(#"{"accent":"green"}"#.utf8))
        XCTAssertTrue(older.openOnHover)
    }
}
