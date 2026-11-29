import Darwin
import Foundation
import IOKit.ps
import NexIslandCore

/// Reads CPU, memory, battery and network counters straight from the kernel.
///
/// The same sources Activity Monitor uses, with no helper process, no
/// entitlement and no permission prompt.
@MainActor
public final class MachSystemMetricsSampler: SystemMetricsSampling {

    private let host = mach_host_self()
    private let pageSize = UInt64(getpagesize())

    public init() {}

    public func sample() -> SystemSample {
        let network = networkBytes()
        return SystemSample(
            timestamp: Date(),
            cpu: cpuTicks(),
            memoryUsed: memoryUsed(),
            memoryTotal: ProcessInfo.processInfo.physicalMemory,
            battery: battery(),
            networkBytesIn: network.in,
            networkBytesOut: network.out
        )
    }

    // MARK: CPU

    private func cpuTicks() -> SystemSample.CPUTicks {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return .init(user: 0, system: 0, idle: 0, nice: 0) }

        let ticks = info.cpu_ticks
        return .init(
            user: UInt64(ticks.0),
            system: UInt64(ticks.1),
            idle: UInt64(ticks.2),
            nice: UInt64(ticks.3)
        )
    }

    // MARK: Memory

    /// "Memory Used" as Activity Monitor reports it: app memory (anonymous
    /// pages that are not purgeable) plus wired plus compressed.
    private func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }

        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeable ? internalPages - purgeable : 0
        let pages = appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return pages * pageSize
    }

    // MARK: Battery

    private func battery() -> SystemSample.Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let current = description[kIOPSCurrentCapacityKey] as? Double,
                  let maximum = description[kIOPSMaxCapacityKey] as? Double,
                  maximum > 0 else { continue }

            return SystemSample.Battery(
                level: current / maximum,
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isOnACPower: (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            )
        }
        return nil
    }

    // MARK: Network

    /// Total bytes across every non-loopback interface.
    private func networkBytes() -> (in: UInt64, out: UInt64) {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return (0, 0) }
        defer { freeifaddrs(head) }

        var received: UInt64 = 0
        var sent: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            let flags = Int32(entry.pointee.ifa_flags)
            if let address = entry.pointee.ifa_addr,
               address.pointee.sa_family == UInt8(AF_LINK),
               flags & IFF_LOOPBACK == 0,
               let data = entry.pointee.ifa_data {
                let interface = data.assumingMemoryBound(to: if_data.self).pointee
                received += UInt64(interface.ifi_ibytes)
                sent += UInt64(interface.ifi_obytes)
            }
            cursor = entry.pointee.ifa_next
        }
        return (received, sent)
    }
}
