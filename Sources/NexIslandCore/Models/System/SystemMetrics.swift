import Foundation

/// Raw counters read from the kernel at one instant.
///
/// CPU and network are cumulative counters, so a single sample says nothing;
/// two samples and the time between them do. That arithmetic is
/// `SystemMetricsCalculator`, kept pure so it can be tested with numbers
/// instead of with a busy machine.
public struct SystemSample: Equatable, Sendable {
    public struct CPUTicks: Equatable, Sendable {
        public var user: UInt64
        public var system: UInt64
        public var idle: UInt64
        public var nice: UInt64
        public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
            self.user = user; self.system = system; self.idle = idle; self.nice = nice
        }
        public var busy: UInt64 { user &+ system &+ nice }
        public var total: UInt64 { busy &+ idle }
    }

    public struct Battery: Equatable, Sendable {
        /// `0...1`.
        public var level: Double
        public var isCharging: Bool
        public var isOnACPower: Bool
        public init(level: Double, isCharging: Bool, isOnACPower: Bool) {
            self.level = min(1, max(0, level)); self.isCharging = isCharging; self.isOnACPower = isOnACPower
        }
    }

    public var timestamp: Date
    public var cpu: CPUTicks
    public var memoryUsed: UInt64
    public var memoryTotal: UInt64
    /// `nil` on Macs with no battery.
    public var battery: Battery?
    public var networkBytesIn: UInt64
    public var networkBytesOut: UInt64

    public init(
        timestamp: Date, cpu: CPUTicks, memoryUsed: UInt64, memoryTotal: UInt64,
        battery: Battery?, networkBytesIn: UInt64, networkBytesOut: UInt64
    ) {
        self.timestamp = timestamp; self.cpu = cpu
        self.memoryUsed = memoryUsed; self.memoryTotal = memoryTotal
        self.battery = battery
        self.networkBytesIn = networkBytesIn; self.networkBytesOut = networkBytesOut
    }
}

/// What the System tab shows.
public struct SystemSnapshot: Equatable, Sendable {
    /// `0...1`, or `nil` until two samples exist.
    public var cpuUsage: Double?
    public var memoryUsed: UInt64
    public var memoryTotal: UInt64
    public var battery: SystemSample.Battery?
    /// Bytes per second, or `nil` until two samples exist.
    public var downloadRate: Double?
    public var uploadRate: Double?

    public var memoryFraction: Double {
        memoryTotal == 0 ? 0 : min(1, Double(memoryUsed) / Double(memoryTotal))
    }
}

public enum SystemMetricsCalculator {

    public static func snapshot(previous: SystemSample?, current: SystemSample) -> SystemSnapshot {
        var snapshot = SystemSnapshot(
            cpuUsage: nil,
            memoryUsed: current.memoryUsed,
            memoryTotal: current.memoryTotal,
            battery: current.battery,
            downloadRate: nil,
            uploadRate: nil
        )
        guard let previous else { return snapshot }

        let totalDelta = delta(previous.cpu.total, current.cpu.total)
        let busyDelta = delta(previous.cpu.busy, current.cpu.busy)
        if totalDelta > 0 {
            snapshot.cpuUsage = min(1, Double(busyDelta) / Double(totalDelta))
        }

        let elapsed = current.timestamp.timeIntervalSince(previous.timestamp)
        if elapsed > 0 {
            snapshot.downloadRate = Double(delta(previous.networkBytesIn, current.networkBytesIn)) / elapsed
            snapshot.uploadRate = Double(delta(previous.networkBytesOut, current.networkBytesOut)) / elapsed
        }
        return snapshot
    }

    /// A counter that went *down* wrapped or was reset (interface counters are
    /// 32-bit, and an interface going away drops its total). Either way the
    /// honest reading for that interval is "unknown", reported as zero rather
    /// than as a huge bogus spike.
    static func delta(_ before: UInt64, _ after: UInt64) -> UInt64 {
        after >= before ? after - before : 0
    }

    /// "1.2 MB/s", "340 KB/s", "0 B/s".
    public static func formatRate(_ bytesPerSecond: Double) -> String {
        formatBytes(bytesPerSecond) + "/s"
    }

    public static func formatBytes(_ bytes: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = max(0, bytes)
        var index = 0
        while value >= 1000, index < units.count - 1 {
            value /= 1000
            index += 1
        }
        if index == 0 { return "\(Int(value)) B" }
        return value >= 100
            ? String(format: "%.0f %@", value, units[index])
            : String(format: "%.1f %@", value, units[index])
    }
}

/// Fixed-length history for sparklines.
public struct RollingSeries: Equatable, Sendable {
    public private(set) var values: [Double] = []
    public let capacity: Int

    public init(capacity: Int) { self.capacity = max(1, capacity) }

    public mutating func append(_ value: Double) {
        values.append(value)
        if values.count > capacity { values.removeFirst(values.count - capacity) }
    }
}
