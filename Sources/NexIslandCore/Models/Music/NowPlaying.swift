import Foundation

/// A music app NexIsland can follow.
public enum MusicSource: String, CaseIterable, Codable, Sendable {
    case appleMusic
    case spotify

    public var title: String {
        switch self {
        case .appleMusic: "Apple Music"
        case .spotify: "Spotify"
        }
    }

    public var bundleIdentifier: String {
        switch self {
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }

    public var systemImage: String {
        switch self {
        case .appleMusic: "music.note"
        case .spotify: "dot.radiowaves.left.and.right"
        }
    }
}

public enum PlaybackState: String, Codable, Sendable {
    case playing
    case paused
    case stopped
}

/// Whether NexIsland may send Apple Events to a music app.
///
/// Following playback needs no permission at all — both apps broadcast their
/// state — but artwork, an exact position and the playback controls do.
public enum AutomationPermission: Equatable, Sendable {
    case granted
    /// Asking would show the system consent prompt.
    case notDetermined
    case denied
    /// The app is not running, so the question cannot be asked yet.
    case unknown
}

/// The track a player is on, and where in it.
///
/// Like the Pomodoro timer, position is stored as *a reading at a moment*
/// (`position` at `capturedAt`) and extrapolated on every draw, so the progress
/// bar moves without anything polling the player.
public struct NowPlaying: Equatable, Sendable {

    public var source: MusicSource
    public var trackID: String
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval
    public var position: TimeInterval
    public var capturedAt: Date
    public var state: PlaybackState
    public var artworkData: Data?

    public init(
        source: MusicSource,
        trackID: String,
        title: String,
        artist: String = "",
        album: String = "",
        duration: TimeInterval = 0,
        position: TimeInterval = 0,
        capturedAt: Date = Date(),
        state: PlaybackState = .playing,
        artworkData: Data? = nil
    ) {
        self.source = source
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration)
        self.position = max(0, position)
        self.capturedAt = capturedAt
        self.state = state
        self.artworkData = artworkData
    }

    public var isPlaying: Bool { state == .playing }

    /// Seconds into the track at `now`, never past its end.
    public func elapsed(at now: Date) -> TimeInterval {
        let base = isPlaying ? position + max(0, now.timeIntervalSince(capturedAt)) : position
        guard duration > 0 else { return max(0, base) }
        return min(max(0, base), duration)
    }

    public func remaining(at now: Date) -> TimeInterval {
        max(0, duration - elapsed(at: now))
    }

    /// `0...1`, or `0` for a stream with no known length.
    public func progress(at now: Date) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, elapsed(at: now) / duration))
    }

    /// "Artist — Album", skipping whatever is missing.
    public var subtitle: String {
        [artist, album].filter { !$0.isEmpty }.joined(separator: " — ")
    }
}

public enum MusicCommand: String, CaseIterable, Sendable {
    case playPause
    case nextTrack
    case previousTrack
}

/// Which player the island should show when more than one is open.
public enum NowPlayingSelection {

    /// Something playing beats something paused; between equals, the player
    /// the user touched last wins, then whichever reported most recently.
    /// Stopped players are never shown.
    public static func choose(
        _ candidates: [NowPlaying],
        lastActive: MusicSource?
    ) -> NowPlaying? {
        let playing = candidates.filter(\.isPlaying)
        if !playing.isEmpty { return pick(playing, lastActive: lastActive) }

        let paused = candidates.filter { $0.state == .paused }
        if !paused.isEmpty { return pick(paused, lastActive: lastActive) }

        return nil
    }

    private static func pick(_ candidates: [NowPlaying], lastActive: MusicSource?) -> NowPlaying? {
        if let lastActive, let preferred = candidates.first(where: { $0.source == lastActive }) {
            return preferred
        }
        return candidates.max { $0.capturedAt < $1.capturedAt }
    }
}
