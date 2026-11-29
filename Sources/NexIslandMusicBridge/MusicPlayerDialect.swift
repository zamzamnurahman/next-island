import Foundation
import NexIslandCore

/// Everything that differs between Apple Music and Spotify.
///
/// Both status scripts reply with the *same* list shape, so one parser serves
/// both players:
/// `{state, trackID, name, artist, album, durationSeconds, positionSeconds, artworkURL}`
/// or `{"stopped"}`.
struct MusicPlayerDialect: Sendable {

    let source: MusicSource
    let changeNotification: String
    let statusScript: String
    /// Returns raw image data, for players that expose artwork that way.
    let artworkScript: String?
    let commandScripts: [MusicCommand: String]

    static let appleMusic = MusicPlayerDialect(
        source: .appleMusic,
        changeNotification: "com.apple.Music.playerInfo",
        statusScript: """
        tell application id "com.apple.Music"
            set st to (player state as string)
            if st is "stopped" then return {st}
            set t to current track
            set d to 0
            set al to ""
            set pos to 0
            try
                set d to duration of t
            end try
            try
                set al to album of t
            end try
            try
                set pos to player position
            end try
            return {st, (persistent ID of t), (name of t), (artist of t), al, d, pos, ""}
        end tell
        """,
        artworkScript: """
        tell application id "com.apple.Music"
            try
                return raw data of artwork 1 of current track
            on error
                return missing value
            end try
        end tell
        """,
        commandScripts: [
            .playPause: #"tell application id "com.apple.Music" to playpause"#,
            .nextTrack: #"tell application id "com.apple.Music" to next track"#,
            .previousTrack: #"tell application id "com.apple.Music" to previous track"#
        ]
    )

    static let spotify = MusicPlayerDialect(
        source: .spotify,
        changeNotification: "com.spotify.client.PlaybackStateChanged",
        statusScript: """
        tell application id "com.spotify.client"
            set st to (player state as string)
            if st is "stopped" then return {st}
            set t to current track
            set d to 0
            set al to ""
            set art to ""
            try
                set d to (duration of t) / 1000
            end try
            try
                set al to album of t
            end try
            try
                set art to artwork url of t
            end try
            return {st, (id of t), (name of t), (artist of t), al, d, player position, art}
        end tell
        """,
        artworkScript: nil,
        commandScripts: [
            .playPause: #"tell application id "com.spotify.client" to playpause"#,
            .nextTrack: #"tell application id "com.spotify.client" to next track"#,
            .previousTrack: #"tell application id "com.spotify.client" to previous track"#
        ]
    )
}
