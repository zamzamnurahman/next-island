import AppKit
import NexIslandCore
import NexIslandShell
import SwiftUI

/// Album art, or a placeholder in the player's colours when there is none.
struct ArtworkView: View {

    @Environment(\.islandTheme) private var theme

    let data: Data?
    let source: MusicSource
    let size: CGFloat
    var cornerRadius: CGFloat = 8

    var body: some View {
        Group {
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [MusicSourceStyle.tint(for: source).opacity(0.55), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.36, weight: .light))
                        .foregroundStyle(theme.textPrimary.opacity(0.8))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

enum MusicSourceStyle {
    static func tint(for source: MusicSource) -> Color {
        switch source {
        case .appleMusic: Color(red: 0.98, green: 0.24, blue: 0.35)
        case .spotify: Color(red: 0.12, green: 0.84, blue: 0.38)
        }
    }
}
