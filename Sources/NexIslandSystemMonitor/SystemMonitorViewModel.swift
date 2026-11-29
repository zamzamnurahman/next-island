import Foundation
import NexIslandCore
import Observation

@MainActor
@Observable
public final class SystemMonitorViewModel {

    public private(set) var snapshot: SystemSnapshot?
    public private(set) var cpuHistory = RollingSeries(capacity: 40)
    public private(set) var downloadHistory = RollingSeries(capacity: 40)
    public private(set) var isMonitoring = false

    private let sampler: any SystemMetricsSampling
    private var previous: SystemSample?

    public static let interval: Duration = .seconds(2)

    public init(sampler: any SystemMetricsSampling) {
        self.sampler = sampler
    }

    public func sampleOnce() {
        let current = sampler.sample()
        let next = SystemMetricsCalculator.snapshot(previous: previous, current: current)
        previous = current
        snapshot = next
        if let cpu = next.cpuUsage { cpuHistory.append(cpu) }
        if let rate = next.downloadRate { downloadHistory.append(rate) }
    }

    /// Samples while the caller's task lives.
    ///
    /// Called from the tab's `.task`, which SwiftUI cancels when the tab leaves
    /// the screen — so the monitor costs nothing unless someone is looking at
    /// it. That is the plan's "minimal CPU usage when idle" taken literally.
    public func monitor() async {
        isMonitoring = true
        defer { isMonitoring = false }
        while !Task.isCancelled {
            sampleOnce()
            try? await Task.sleep(for: Self.interval)
        }
    }

    /// Battery reading for the compact bar, refreshed rarely.
    public func batteryOnly() -> SystemSample.Battery? {
        sampler.sample().battery
    }
}
