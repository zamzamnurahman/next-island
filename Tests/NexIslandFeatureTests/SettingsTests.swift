import Foundation
import NexIslandCore
import NexIslandShell
import SwiftUI
import XCTest
@testable import NexIslandSettings

@MainActor
final class StubLaunchAtLogin: LaunchAtLoginControlling {
    var state: LaunchAtLoginState = .disabled
    var failure: Error?
    var stateAfterEnable: LaunchAtLoginState = .enabled
    func refresh() {}
    func setEnabled(_ enabled: Bool) throws {
        if let failure { throw failure }
        state = enabled ? stateAfterEnable : .disabled
    }
}

@MainActor
final class SettingsTests: XCTestCase {

    private var preferences: InMemoryPreferencesStore!
    private var launch: StubLaunchAtLogin!
    private var applied: [IslandSettings] = []
    private var hotKeyAccepted = true

    private let modules = [
        ModuleDescriptor(id: "tasks", title: "Tasks", systemImage: "checklist"),
        ModuleDescriptor(id: "calendar", title: "Calendar", systemImage: "calendar"),
        ModuleDescriptor(id: "pomodoro", title: "Focus", systemImage: "timer"),
        ModuleDescriptor(id: "music", title: "Music", systemImage: "music.note")
    ]

    override func setUp() async throws {
        try await super.setUp()
        preferences = InMemoryPreferencesStore()
        launch = StubLaunchAtLogin()
        applied = []
        hotKeyAccepted = true
    }

    private func makeViewModel() -> SettingsViewModel {
        SettingsViewModel(modules: modules, preferences: preferences, launchController: launch) { [unowned self] in
            applied.append($0)
            return hotKeyAccepted
        }
    }

    // MARK: Applying

    func testEditsArePersistedAndAppliedImmediately() {
        let viewModel = makeViewModel()
        viewModel.update { $0.accent = .green }

        XCTAssertEqual(preferences.islandSettings.accent, .green)
        XCTAssertEqual(applied.last?.accent, .green)
    }

    func testANoOpEditDoesNotReapply() {
        let viewModel = makeViewModel()
        viewModel.update { $0.accent = .blue }
        XCTAssertTrue(applied.isEmpty)
    }

    func testARefusedShortcutIsReported() {
        hotKeyAccepted = false
        let viewModel = makeViewModel()
        viewModel.update { $0.hotKey = .optionCommandN }
        XCTAssertFalse(viewModel.hotKeyRegistered)
    }

    func testRestoreDefaults() {
        preferences.islandSettings = IslandSettings(accent: .pink, hiddenModules: ["music"])
        let viewModel = makeViewModel()
        viewModel.resetToDefaults()
        XCTAssertEqual(preferences.islandSettings, .default)
    }

    // MARK: Modules

    func testReorderingModules() {
        let viewModel = makeViewModel()
        viewModel.move("music", by: -3)
        XCTAssertEqual(viewModel.orderedModules.map(\.id), ["music", "tasks", "calendar", "pomodoro"])
        XCTAssertFalse(viewModel.canMove("music", by: -1))
        XCTAssertTrue(viewModel.canMove("music", by: 1))
    }

    func testHidingAndShowingModules() {
        let viewModel = makeViewModel()
        viewModel.setVisible("calendar", false)
        XCTAssertFalse(viewModel.isVisible("calendar"))
        viewModel.setVisible("calendar", true)
        XCTAssertTrue(viewModel.isVisible("calendar"))
    }

    func testTheLastVisibleModuleStays() {
        let viewModel = makeViewModel()
        for id in ["tasks", "calendar", "pomodoro"] { viewModel.setVisible(id, false) }
        XCTAssertFalse(viewModel.canHide("music"))

        viewModel.setVisible("music", false)
        XCTAssertTrue(viewModel.isVisible("music"), "An empty dashboard is not a valid configuration")
    }

    // MARK: Launch at login

    func testLaunchAtLoginToggles() {
        let viewModel = makeViewModel()
        viewModel.setLaunchAtLogin(true)
        XCTAssertEqual(viewModel.launchAtLogin, .enabled)
        viewModel.setLaunchAtLogin(false)
        XCTAssertEqual(viewModel.launchAtLogin, .disabled)
    }

    func testApprovalPendingCountsAsOn() {
        launch.stateAfterEnable = .requiresApproval
        let viewModel = makeViewModel()
        viewModel.setLaunchAtLogin(true)
        XCTAssertTrue(viewModel.launchAtLogin.isOn)
    }

    func testALaunchAtLoginFailureIsShown() {
        launch.failure = CocoaError(.featureUnsupported)
        let viewModel = makeViewModel()
        viewModel.setLaunchAtLogin(true)
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.launchAtLogin, .disabled)
    }

    // MARK: Island arrangement

    func testTheDashboardFollowsOrderAndVisibility() {
        let island = IslandViewModel()
        for id in ["a", "b", "c"] { island.modules.register(FakeModule(id: id)) }

        island.moduleOrder = ["c"]
        island.hiddenModuleIDs = ["a"]
        XCTAssertEqual(island.visibleModules.map(\.id), ["c", "b"])
        XCTAssertEqual(island.selectedModule?.id, "c")

        island.selectedModuleID = "a"
        XCTAssertEqual(island.selectedModule?.id, "c", "A hidden tab can never be the one shown")
    }

    func testHiddenModulesLoseTheirCompactAccessory() {
        let island = IslandViewModel()
        island.modules.register(FakeModule(id: "a", hasAccessory: true))
        island.modules.register(FakeModule(id: "b", hasAccessory: true))
        island.hiddenModuleIDs = ["a"]
        XCTAssertEqual(island.compactAccessories().map(\.id), ["b"])
    }

    // MARK: Rendering

    func testTheSettingsWindowRendersInEveryLaunchState() {
        let states: [LaunchAtLoginState] = [.enabled, .disabled, .requiresApproval, .unavailable(reason: "needs a bundle")]
        for state in states {
            launch.state = state
            let viewModel = makeViewModel()
            let renderer = ImageRenderer(content: SettingsView(viewModel: viewModel) {}.frame(width: 520, height: 900))
            XCTAssertNotNil(renderer.nsImage)
        }

        hotKeyAccepted = false
        let viewModel = makeViewModel()
        viewModel.update { $0.hotKey = .controlCommandJ }
        viewModel.setLaunchAtLogin(true)
        XCTAssertNotNil(ImageRenderer(content: SettingsView(viewModel: viewModel) {}.frame(width: 520, height: 900)).nsImage)
    }

    func testTheIslandRendersOnTheAdaptiveSurface() {
        let island = IslandViewModel(theme: IslandSettings(surface: .adaptive, accent: .purple).theme)
        island.state = .expanded
        island.modules.register(FakeModule(id: "a"))
        XCTAssertNotNil(ImageRenderer(content: IslandRootView(viewModel: island).frame(width: 700, height: 360)).nsImage)
    }
}

@MainActor
private final class FakeModule: IslandModule {
    let id: String
    let title: String
    let systemImage = "square"
    let hasAccessory: Bool
    init(id: String, hasAccessory: Bool = false) {
        self.id = id
        self.title = id.uppercased()
        self.hasAccessory = hasAccessory
    }
    func compactAccessory() -> AnyView? { hasAccessory ? AnyView(Text(id)) : nil }
    func expandedContent() -> AnyView { AnyView(Text(title)) }
}
