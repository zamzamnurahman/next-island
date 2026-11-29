import Foundation
import NexIslandCore

/// What a player reported.
enum ParsedPlayerReport: Equatable {
    case stopped
    case track(NowPlaying, artworkURL: URL?)
}

/// Turns player replies into `NowPlaying`. Pure, so both reply formats are
/// covered by fixtures rather than by a real player.
enum MusicReplyParser {

    // MARK: AppleScript status replies

    static func parseStatus(
        _ value: AppleScriptValue,
        source: MusicSource,
        capturedAt: Date
    ) -> ParsedPlayerReport? {
        guard case .list(let items) = value, let rawState = items.first?.stringValue else {
            return nil
        }

        let state = playbackState(from: rawState)
        guard state != .stopped else { return .stopped }
        guard items.count >= 7 else { return nil }

        let trackID = items[1].stringValue ?? ""
        let title = items[2].stringValue ?? ""
        guard !title.isEmpty || !trackID.isEmpty else { return .stopped }

        let artworkURL = items.count > 7
            ? items[7].stringValue.flatMap { $0.isEmpty ? nil : URL(string: $0) }
            : nil

        let nowPlaying = NowPlaying(
            source: source,
            trackID: trackID.isEmpty ? title : trackID,
            title: title.isEmpty ? "Unknown track" : title,
            artist: items[3].stringValue ?? "",
            album: items[4].stringValue ?? "",
            duration: items[5].doubleValue ?? 0,
            position: items[6].doubleValue ?? 0,
            capturedAt: capturedAt,
            state: state
        )
        return .track(nowPlaying, artworkURL: artworkURL)
    }

    // MARK: Distributed notifications

    /// Reads a player's own broadcast. No Apple Events, so no permission is
    /// needed — this is what lets the island follow playback before the user
    /// has granted anything.
    ///
    /// Apple Music's broadcast carries no position, so it is estimated: the
    /// same track continues from where the previous reading left it, a new
    /// track starts from zero.
    static func parseNotification(
        _ userInfo: [AnyHashable: Any],
        source: MusicSource,
        previous: NowPlaying?,
        receivedAt now: Date
    ) -> ParsedPlayerReport? {
        guard let rawState = userInfo["Player State"] as? String else { return nil }
        let state = playbackState(from: rawState)
        guard state != .stopped else { return .stopped }

        let title = userInfo["Name"] as? String ?? ""
        let trackID: String
        switch source {
        case .appleMusic:
            trackID = appleMusicPersistentID(userInfo["PersistentID"] ?? userInfo["Persistent ID"]) ?? title
        case .spotify:
            trackID = userInfo["Track ID"] as? String ?? title
        }
        guard !title.isEmpty || !trackID.isEmpty else { return .stopped }

        let durationMilliseconds: Double? = switch source {
        case .appleMusic: number(userInfo["Total Time"])
        case .spotify: number(userInfo["Duration"])
        }

        let position: TimeInterval
        if let reported = number(userInfo["Playback Position"]) {
            position = reported
        } else if let previous, previous.source == source, previous.trackID == trackID {
            position = previous.elapsed(at: now)
        } else {
            position = 0
        }

        let sameTrack = previous?.trackID == trackID && previous?.source == source

        let nowPlaying = NowPlaying(
            source: source,
            trackID: trackID,
            title: title.isEmpty ? "Unknown track" : title,
            artist: userInfo["Artist"] as? String ?? "",
            album: userInfo["Album"] as? String ?? "",
            duration: (durationMilliseconds ?? 0) / 1000,
            position: position,
            capturedAt: now,
            state: state,
            // Artwork never travels in the broadcast; keep what we had.
            artworkData: sameTrack ? previous?.artworkData : nil
        )
        return .track(nowPlaying, artworkURL: nil)
    }

    // MARK: Helpers

    static func playbackState(from raw: String) -> PlaybackState {
        switch raw.lowercased() {
        case "playing", "fast forwarding", "rewinding": .playing
        case "paused": .paused
        default: .stopped
        }
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: number.doubleValue
        case let double as Double: double
        case let int as Int: Double(int)
        case let string as String: Double(string)
        default: nil
        }
    }

    /// Apple Music broadcasts the persistent ID as a signed 64-bit integer,
    /// while AppleScript reports the same ID as 16 upper-case hex digits. They
    /// are normalised to the AppleScript form so a broadcast and a scripted
    /// reading of the same track agree on its identity.
    static func appleMusicPersistentID(_ value: Any?) -> String? {
        switch value {
        case let string as String:
            return string.uppercased()
        case let number as NSNumber:
            let hex = String(UInt64(bitPattern: number.int64Value), radix: 16, uppercase: true)
            return String(repeating: "0", count: max(0, 16 - hex.count)) + hex
        default:
            return nil
        }
    }
}
