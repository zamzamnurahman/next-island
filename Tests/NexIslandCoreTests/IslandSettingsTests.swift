import Foundation
import SwiftUI
import XCTest
@testable import NexIslandCore

final class IslandSettingsTests: XCTestCase {

    // MARK: Coding

    func testSettingsRoundTrip() throws {
        let settings = IslandSettings(
            surface: .adaptive, accent: .teal, moduleOrder: ["music", "tasks"],
            hiddenModules: ["calendar"], hotKey: .controlOptionSpace,
            pomodoroAlerts: false, calendarReminders: true, reminderLeadMinutes: 15
        )
        let decoded = try JSONDecoder().decode(IslandSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded, settings)
    }

    func testMissingFieldsFallBackIndividually() throws {
        // As an older build would have written it: only two keys.
        let json = Data(#"{"accent":"pink","hotKey":"off"}"#.utf8)
        let decoded = try JSONDecoder().decode(IslandSettings.self, from: json)

        XCTAssertEqual(decoded.accent, .pink)
        XCTAssertEqual(decoded.hotKey, .off)
        XCTAssertEqual(decoded.surface, .dark)
        XCTAssertTrue(decoded.pomodoroAlerts)
        XCTAssertEqual(decoded.reminderLeadMinutes, 5)
    }

    func testAnUnknownValueResetsOnlyThatField() throws {
        // As a newer build might write it.
        let json = Data(#"{"accent":"chartreuse","surface":"adaptive","hotKey":"hyperKeyQ"}"#.utf8)
        let decoded = try JSONDecoder().decode(IslandSettings.self, from: json)

        XCTAssertEqual(decoded.accent, .blue)
        XCTAssertEqual(decoded.hotKey, .optionCommandI)
        XCTAssertEqual(decoded.surface, .adaptive, "A bad field must not take good ones with it")
    }

    func testReminderLeadIsAtLeastAMinute() {
        XCTAssertEqual(IslandSettings(reminderLeadMinutes: 0).reminderLeadMinutes, 1)
    }

    // MARK: Notification gating

    func testAlertsAreGatedByCategory() {
        var settings = IslandSettings.default
        XCTAssertTrue(settings.allowsNotification(id: IslandNotificationID.pomodoroPhaseComplete))

        settings.pomodoroAlerts = false
        XCTAssertFalse(settings.allowsNotification(id: IslandNotificationID.pomodoroPhaseComplete))
        XCTAssertTrue(settings.allowsNotification(id: IslandNotificationID.calendarNextEvent))

        settings.calendarReminders = false
        XCTAssertFalse(settings.allowsNotification(id: IslandNotificationID.calendarNextEvent))
        XCTAssertTrue(settings.allowsNotification(id: "something.else"), "Unknown categories are never silenced")
    }

    @MainActor
    func testTheGateCancelsInsteadOfScheduling() {
        let base = RecordingScheduler()
        var allowed = true
        let gate = GatedNotificationScheduler(base: base) { _ in allowed }
        let request = IslandNotificationRequest(id: "a", title: "t", body: "b", fireDate: .distantFuture)

        gate.schedule(request)
        XCTAssertEqual(base.scheduled.map(\.id), ["a"])

        allowed = false
        gate.schedule(request)
        XCTAssertEqual(base.scheduled.count, 1)
        XCTAssertEqual(base.cancelled, ["a"], "A disallowed alert must not linger from before")
    }

    // MARK: Theme

    func testThemeFollowsSurfaceAndAccent() {
        let dark = IslandSettings(surface: .dark, accent: .orange).theme
        XCTAssertEqual(dark.surface, .dark)
        let c = AccentChoice.orange.components
        XCTAssertEqual(dark.accent, Color(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: 1))
        XCTAssertEqual(IslandSettings(surface: .adaptive).theme.surface, .adaptive)
    }

    // MARK: Shortcuts

    func testEveryShortcutPresetIsDistinctAndUsesAModifier() {
        let bindings = HotKeyPreset.allCases.compactMap(\.binding)
        XCTAssertEqual(bindings.count, HotKeyPreset.allCases.count - 1)
        XCTAssertNil(HotKeyPreset.off.binding)

        let keys = Set(bindings.map { "\($0.keyCode)-\($0.modifiers.rawValue)" })
        XCTAssertEqual(keys.count, bindings.count)
        XCTAssertTrue(bindings.allSatisfy { !$0.modifiers.isEmpty }, "A bare key would fire while typing")
    }

    // MARK: Module arrangement

    func testPreferredOrderComesFirstAndNewModulesAppendInRegistrationOrder() {
        XCTAssertEqual(
            ModuleArrangement.ordered(["tasks", "calendar", "focus", "music"], preferred: ["music", "tasks"]),
            ["music", "tasks", "calendar", "focus"]
        )
    }

    func testModulesThatNoLongerExistAreDropped() {
        XCTAssertEqual(ModuleArrangement.ordered(["a", "b"], preferred: ["gone", "b", "b"]), ["b", "a"])
    }

    func testHiddenModulesAreFilteredOut() {
        XCTAssertEqual(ModuleArrangement.visible(["a", "b", "c"], preferred: ["c"], hidden: ["a"]), ["c", "b"])
    }

    func testMovingClampsToTheEnds() {
        XCTAssertEqual(ModuleArrangement.moving("b", by: -1, in: ["a", "b", "c"]), ["b", "a", "c"])
        XCTAssertEqual(ModuleArrangement.moving("b", by: 5, in: ["a", "b", "c"]), ["a", "c", "b"])
        XCTAssertEqual(ModuleArrangement.moving("a", by: -3, in: ["a", "b"]), ["a", "b"])
        XCTAssertEqual(ModuleArrangement.moving("z", by: 1, in: ["a", "b"]), ["a", "b"])
    }

    func testTheLastVisibleModuleCannotBeHidden() {
        XCTAssertTrue(ModuleArrangement.canHide("a", available: ["a", "b"], hidden: []))
        XCTAssertFalse(ModuleArrangement.canHide("a", available: ["a", "b"], hidden: ["b"]))
    }
}

@MainActor
private final class RecordingScheduler: IslandNotificationScheduling {
    var isAvailable = true
    var authorization: NotificationAuthorization = .authorized
    var scheduled: [IslandNotificationRequest] = []
    var cancelled: [String] = []
    func refreshAuthorization() async {}
    func requestAuthorization() async -> NotificationAuthorization { authorization }
    func schedule(_ request: IslandNotificationRequest) { scheduled.append(request) }
    func cancel(id: String) { cancelled.append(id) }
}
