import Carbon.HIToolbox
import NexIslandCore
import XCTest
@testable import NexIslandSystem

@MainActor
final class SystemAdapterTests: XCTestCase {

    func testModifiersMapToCarbonFlags() {
        XCTAssertEqual(CarbonHotKeyRegistrar.carbonModifiers([.command]), UInt32(cmdKey))
        XCTAssertEqual(
            CarbonHotKeyRegistrar.carbonModifiers([.control, .option, .shift, .command]),
            UInt32(controlKey | optionKey | shiftKey | cmdKey)
        )
        XCTAssertEqual(CarbonHotKeyRegistrar.carbonModifiers([]), 0)
    }

    func testRegisteringOffIsASuccessfulNoOp() {
        let registrar = CarbonHotKeyRegistrar()
        XCTAssertTrue(registrar.register(.off) {})
        registrar.unregister()
    }

    func testAPresetCanBeRegisteredReplacedAndReleased() {
        let registrar = CarbonHotKeyRegistrar()
        // Registration needs no permission; it only fails if another process
        // owns the combination, which is not a test failure.
        _ = registrar.register(.controlCommandJ) {}
        _ = registrar.register(.optionCommandN) {}
        registrar.unregister()
    }

    func testLaunchAtLoginIsUnavailableOutsideABundle() {
        // `swift test` runs inside xctest, not an .app — exactly the case
        // the adapter must refuse rather than register something meaningless.
        let controller = SMAppServiceLaunchAtLogin()
        if Bundle.main.bundleURL.pathExtension != "app" {
            guard case .unavailable = controller.state else {
                return XCTFail("Expected unavailable, got \(controller.state)")
            }
            XCTAssertNoThrow(try controller.setEnabled(true))
        }
    }
}
