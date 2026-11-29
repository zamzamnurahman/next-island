import Foundation

/// Reads kernel counters. Cheap — microseconds — so it runs on the main actor.
@MainActor
public protocol SystemMetricsSampling: AnyObject {
    func sample() -> SystemSample
}
