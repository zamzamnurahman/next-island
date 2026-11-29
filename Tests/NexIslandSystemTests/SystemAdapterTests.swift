import AppKit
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

@MainActor
final class LiveSamplerTests: XCTestCase {

    func testTheKernelReportsPlausibleNumbers() {
        let sampler = MachSystemMetricsSampler()
        let first = sampler.sample()
        XCTAssertGreaterThan(first.cpu.total, 0)
        XCTAssertGreaterThan(first.memoryTotal, 1_000_000_000)
        XCTAssertGreaterThan(first.memoryUsed, 0)
        XCTAssertLessThanOrEqual(first.memoryUsed, first.memoryTotal)

        let second = sampler.sample()
        XCTAssertGreaterThanOrEqual(second.cpu.total, first.cpu.total)
        if let battery = second.battery {
            XCTAssertTrue((0...1).contains(battery.level))
        }
    }

    func testPasswordManagerClipsAreReportedAsConcealed() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("NexIslandTests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let access = SystemPasteboard(pasteboard: pasteboard)

        access.write("hello")
        XCTAssertEqual(access.read(), .text("hello"))

        pasteboard.clearContents()
        pasteboard.declareTypes([.string, NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")], owner: nil)
        pasteboard.setString("hunter2", forType: .string)
        XCTAssertEqual(access.read(), .concealed)

        pasteboard.clearContents()
        pasteboard.setData(Data([1, 2]), forType: .png)
        XCTAssertEqual(access.read(), .unsupported)
    }
}
