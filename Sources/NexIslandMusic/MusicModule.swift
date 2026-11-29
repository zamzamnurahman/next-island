import NexIslandCore
import NexIslandShell
import SwiftUI

/// Music, as an island module.
@MainActor
public final class MusicModule: IslandModule {

    public let id = "music"
    public let title = "Music"
    public let systemImage = "music.note"

    /// Above tasks and the calendar, below a running Pomodoro: playback is
    /// live, but a focus timer is the thing the user is actively watching.
    public let compactAccessoryPriority = 7

    private let viewModel: MusicViewModel

    public init(providers: [any MusicProviding]) {
        self.viewModel = MusicViewModel(providers: providers)
    }

    public func compactAccessory() -> AnyView? {
        // Paused music is not news; playing music is.
        guard let track = viewModel.nowPlaying, track.isPlaying else { return nil }
        return AnyView(MusicCompactAccessory(track: track))
    }

    public func expandedContent() -> AnyView {
        AnyView(MusicWidgetView(viewModel: viewModel))
    }

    public func refresh() {
        Task { await viewModel.refresh() }
    }
}
