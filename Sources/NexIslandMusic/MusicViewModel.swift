import Foundation
import NexIslandCore
import Observation

/// Presentation state for the Music module.
///
/// Holds no player logic: each `MusicProviding` knows its own app, and
/// `NowPlayingSelection` in the domain decides which one the island shows.
@MainActor
@Observable
public final class MusicViewModel {

    /// Why there is nothing to show.
    public enum Idle: Equatable, Sendable {
        case noPlayerInstalled
        case noPlayerRunning(installed: [MusicSource])
        case nothingPlaying
    }

    // MARK: State

    public private(set) var nowPlaying: NowPlaying?
    public private(set) var statuses: [MusicSource: MusicProviderStatus] = [:]
    public private(set) var automation: [MusicSource: AutomationPermission] = [:]
    public private(set) var lastActiveSource: MusicSource?
    public private(set) var isConnecting = false

    private let providers: [any MusicProviding]

    public init(providers: [any MusicProviding]) {
        self.providers = providers

        for provider in providers {
            provider.observeChanges { [weak self] source in
                self?.providerChanged(source)
            }
        }
        recompute()
    }

    // MARK: Derived

    public var idleReason: Idle? {
        guard nowPlaying == nil else { return nil }

        let installed = providers
            .filter { statuses[$0.source] != .notInstalled }
            .map(\.source)
        if installed.isEmpty { return .noPlayerInstalled }

        let running = providers.contains {
            switch statuses[$0.source] {
            case .stopped, .active, .failed: true
            default: false
            }
        }
        return running ? .nothingPlaying : .noPlayerRunning(installed: installed)
    }

    /// The permission state of the player currently on screen.
    public var currentAutomation: AutomationPermission {
        guard let source = nowPlaying?.source else { return .unknown }
        return automation[source] ?? .unknown
    }

    public var needsConnection: Bool { currentAutomation == .notDetermined }
    public var controlsDenied: Bool { currentAutomation == .denied }

    // MARK: Intent

    /// Quiet refresh: never prompts. Used when the dashboard opens.
    public func refresh() async {
        for provider in providers {
            await provider.refresh(allowPrompt: false)
        }
        recompute()
    }

    /// The user asked for artwork and controls: this one may prompt.
    public func connect() async {
        guard let source = nowPlaying?.source, let provider = provider(for: source) else { return }
        isConnecting = true
        await provider.refresh(allowPrompt: true)
        isConnecting = false
        recompute()
    }

    public func perform(_ command: MusicCommand) async {
        guard let source = nowPlaying?.source, let provider = provider(for: source) else { return }
        lastActiveSource = source
        await provider.perform(command)
        recompute()
    }

    // MARK: Plumbing

    private func providerChanged(_ source: MusicSource) {
        if provider(for: source)?.nowPlaying?.isPlaying == true {
            lastActiveSource = source
        }
        recompute()
    }

    private func recompute() {
        var newStatuses: [MusicSource: MusicProviderStatus] = [:]
        var newAutomation: [MusicSource: AutomationPermission] = [:]
        for provider in providers {
            newStatuses[provider.source] = provider.status
            newAutomation[provider.source] = provider.automation
        }
        statuses = newStatuses
        automation = newAutomation

        let next = NowPlayingSelection.choose(
            providers.compactMap(\.nowPlaying),
            lastActive: lastActiveSource
        )
        if next != nowPlaying { nowPlaying = next }
    }

    private func provider(for source: MusicSource) -> (any MusicProviding)? {
        providers.first { $0.source == source }
    }
}

extension TimeInterval {
    /// `3:07`, `1:02:45` — track time.
    var trackTimeLabel: String {
        let total = Int(max(0, self).rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }
}
