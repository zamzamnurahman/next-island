import NexIslandCore
import NexIslandShell
import SwiftUI

/// Tiny cover and a level meter, beside the notch.
struct MusicCompactAccessory: View {

    let track: NowPlaying

    var body: some View {
        HStack(spacing: 5) {
            ArtworkView(data: track.artworkData, source: track.source, size: 16, cornerRadius: 4)
            EqualizerView(isPlaying: track.isPlaying, tint: MusicSourceStyle.tint(for: track.source))
        }
        .help("\(track.title)\(track.artist.isEmpty ? "" : " — \(track.artist)")")
    }
}
