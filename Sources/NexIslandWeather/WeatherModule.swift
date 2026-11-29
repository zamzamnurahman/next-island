import NexIslandCore
import NexIslandShell
import SwiftUI

@MainActor
public final class WeatherModule: IslandModule {

    public let id = "weather"
    public let title = "Weather"
    public let systemImage = "cloud.sun"
    /// Ambient, never urgent: it only takes the notch's space when nothing
    /// time-sensitive wants it.
    public let compactAccessoryPriority = 1

    let viewModel: WeatherViewModel

    public init(provider: any WeatherProviding, preferences: any PreferencesStoring) {
        viewModel = WeatherViewModel(provider: provider, preferences: preferences)
        viewModel.startPeriodicRefresh()
    }

    public func compactAccessory() -> AnyView? {
        viewModel.report.map { AnyView(WeatherCompactAccessory(report: $0)) }
    }

    public func expandedContent() -> AnyView {
        AnyView(WeatherWidgetView(viewModel: viewModel))
    }

    public func refresh() {
        Task { await viewModel.refreshIfStale() }
    }
}
