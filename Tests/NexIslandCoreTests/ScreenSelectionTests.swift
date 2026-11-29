import XCTest
@testable import NexIslandCore

final class ScreenSelectionTests: XCTestCase {

    func testPrefersANotchedDisplayWhateverItsOrder() {
        let screens = [Fixtures.externalDisplay(), Fixtures.notchedMacBook()]
        let chosen = ScreenSelection.choose(from: screens, strategy: .preferNotched)
        XCTAssertEqual(chosen?.id, Fixtures.notchedMacBook().id)
    }

    func testFallsBackToBuiltInWhenNoDisplayHasANotch() {
        let screens = [Fixtures.externalDisplay(), Fixtures.notchlessMacBook()]
        let chosen = ScreenSelection.choose(from: screens, strategy: .preferNotched)
        XCTAssertEqual(chosen?.id, Fixtures.notchlessMacBook().id)
    }

    func testPrimaryStrategyUsesTheMenuBarDisplay() {
        let screens = [Fixtures.externalDisplay(), Fixtures.notchedMacBook()]
        let chosen = ScreenSelection.choose(from: screens, strategy: .primary)
        XCTAssertEqual(chosen?.id, Fixtures.externalDisplay().id)
    }

    func testBuiltInStrategyIgnoresNotchPresence() {
        let screens = [Fixtures.externalDisplay(), Fixtures.notchlessMacBook()]
        let chosen = ScreenSelection.choose(from: screens, strategy: .builtIn)
        XCTAssertEqual(chosen?.id, Fixtures.notchlessMacBook().id)
    }

    func testNoDisplaysYieldsNoSelection() {
        XCTAssertNil(ScreenSelection.choose(from: [], strategy: .preferNotched))
    }
}
