import NexIslandCore
import NexIslandShell
import SwiftUI

@MainActor
public final class SystemMonitorModule: IslandModule {
    public let id = "system"
    public let title = "System"
    public let systemImage = "gauge.with.dots.needle.50percent"
    /// Only ever shown for a low battery, which outranks ambient information.
    public let compactAccessoryPriority = 6

    let viewModel: SystemMonitorViewModel
    private var battery: SystemSample.Battery?
    private var batteryCheckedAt: Date = .distantPast

    public static let lowBatteryThreshold = 0.15

    public init(sampler: any SystemMetricsSampling) {
        viewModel = SystemMonitorViewModel(sampler: sampler)
    }

    /// Warns about a low, discharging battery and is otherwise silent. The
    /// reading is cached for a minute: the compact bar is redrawn often and
    /// battery level is not that fast.
    public func compactAccessory() -> AnyView? {
        let now = Date()
        if now.timeIntervalSince(batteryCheckedAt) > 60 {
            battery = viewModel.batteryOnly()
            batteryCheckedAt = now
        }
        guard let battery, !battery.isCharging, !battery.isOnACPower,
              battery.level < Self.lowBatteryThreshold else { return nil }
        return AnyView(LowBatteryAccessory(level: battery.level))
    }

    public func expandedContent() -> AnyView {
        AnyView(SystemMonitorView(viewModel: viewModel))
    }
}
