import AppKit
import NexIslandCore

/// Discovers displays through `NSScreen` and resolves each one to a
/// `NotchGeometry`. All of the actual arithmetic lives in `NexIslandCore`;
/// this type only bridges AppKit.
@MainActor
public final class ScreenNotchDetector: NotchDetecting {

    public var strategy: ScreenSelection.Strategy
    public var metrics: IslandMetrics

    public init(
        strategy: ScreenSelection.Strategy = .preferNotched,
        metrics: IslandMetrics = .default
    ) {
        self.strategy = strategy
        self.metrics = metrics
    }

    public func currentGeometry() -> NotchGeometry? {
        let snapshots = NSScreen.screens.map { $0.islandSnapshot() }
        guard let chosen = ScreenSelection.choose(from: snapshots, strategy: strategy, metrics: metrics) else {
            IslandLog.notch.error("No displays reported by NSScreen")
            return nil
        }

        let geometry = NotchGeometryResolver.geometry(for: chosen, metrics: metrics)
        IslandLog.notch.info("Island anchored on \(geometry.diagnosticSummary, privacy: .public)")
        return geometry
    }

    public func allGeometries() -> [NotchGeometry] {
        NSScreen.screens
            .map { $0.islandSnapshot() }
            .map { NotchGeometryResolver.geometry(for: $0, metrics: metrics) }
    }
}
