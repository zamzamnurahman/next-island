import Foundation

/// What a music provider can currently say.
public enum MusicProviderStatus: Equatable, Sendable {
    case notInstalled
    case notRunning
    /// Running, but nothing is loaded.
    case stopped
    /// `nowPlaying` is set.
    case active
    case failed(String)
}

/// Music player port.
///
/// Implemented over distributed notifications and AppleScript in
/// `NexIslandMusicBridge`; the Music feature only ever sees this.
@MainActor
public protocol MusicProviding: AnyObject {

    var source: MusicSource { get }
    var status: MusicProviderStatus { get }
    var nowPlaying: NowPlaying? { get }
    var automation: AutomationPermission { get }

    /// Re-reads the player.
    ///
    /// - Parameter allowPrompt: Whether this refresh may show the system's
    ///   Automation consent prompt. Only pass `true` in response to the user
    ///   asking for something that needs it.
    func refresh(allowPrompt: Bool) async

    /// Sends a playback command. Always user-initiated, so it may prompt.
    func perform(_ command: MusicCommand) async

    /// Called after the provider's state changes on its own — the player
    /// broadcast a new track, the app launched or quit.
    func observeChanges(_ handler: @escaping @MainActor (MusicSource) -> Void)
}
