import NexIslandCore
import NexIslandShell
import SwiftUI

/// The Music dashboard: artwork, track, progress, controls.
struct MusicWidgetView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: MusicViewModel

    var body: some View {
        Group {
            if let track = viewModel.nowPlaying {
                player(for: track)
            } else {
                idleState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Player

    private func player(for track: NowPlaying) -> some View {
        HStack(alignment: .top, spacing: 18) {
            ArtworkView(data: track.artworkData, source: track.source, size: 132, cornerRadius: 12)
                .shadow(color: .black.opacity(0.35), radius: 10, y: 4)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    IslandTag(
                        title: track.source.title,
                        systemImage: track.source.systemImage,
                        tint: MusicSourceStyle.tint(for: track.source)
                    )
                    if !track.isPlaying {
                        IslandTag(title: "Paused", systemImage: "pause.fill")
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                    if !track.subtitle.isEmpty {
                        Text(track.subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                progress(for: track)
                controls(for: track)
                permissionHint
            }
        }
    }

    private func progress(for track: NowPlaying) -> some View {
        Group {
            if track.isPlaying {
                // Ticks only while playing: a paused track has nothing to move.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    progressBar(for: track, at: context.date)
                }
            } else {
                progressBar(for: track, at: Date())
            }
        }
    }

    private func progressBar(for track: NowPlaying, at now: Date) -> some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(MusicSourceStyle.tint(for: track.source))
                        .frame(width: geometry.size.width * track.progress(at: now))
                }
            }
            .frame(height: 4)

            HStack {
                Text(track.elapsed(at: now).trackTimeLabel)
                Spacer()
                Text(track.duration > 0 ? "-" + track.remaining(at: now).trackTimeLabel : "Live")
            }
            .font(.system(size: 9, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(theme.textSecondary)
        }
    }

    private func controls(for track: NowPlaying) -> some View {
        HStack(spacing: 18) {
            controlButton("backward.fill", size: 13, help: "Previous track") {
                Task { await viewModel.perform(.previousTrack) }
            }
            controlButton(track.isPlaying ? "pause.fill" : "play.fill", size: 20, help: track.isPlaying ? "Pause" : "Play") {
                Task { await viewModel.perform(.playPause) }
            }
            .keyboardShortcut(.space, modifiers: [])
            controlButton("forward.fill", size: 13, help: "Next track") {
                Task { await viewModel.perform(.nextTrack) }
            }
        }
        .disabled(viewModel.controlsDenied)
        .opacity(viewModel.controlsDenied ? 0.4 : 1)
    }

    private func controlButton(_ symbol: String, size: CGFloat, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    @ViewBuilder
    private var permissionHint: some View {
        if viewModel.needsConnection {
            HStack(spacing: 6) {
                Text("Artwork and controls need permission.")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                IslandChip(
                    title: viewModel.isConnecting ? "Waiting…" : "Connect",
                    systemImage: "link",
                    isSelected: true
                ) {
                    Task { await viewModel.connect() }
                }
            }
        } else if viewModel.controlsDenied {
            Text("Controls are off. Allow NexIsland under System Settings › Privacy & Security › Automation.")
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Idle

    @ViewBuilder
    private var idleState: some View {
        switch viewModel.idleReason {
        case .noPlayerInstalled:
            IslandEmptyState(
                systemImage: "music.note.list",
                title: "No supported player",
                message: "NexIsland follows Apple Music and Spotify."
            )
        case .noPlayerRunning(let installed):
            IslandEmptyState(
                systemImage: "music.note",
                title: "Nothing playing",
                message: "Start \(installed.map(\.title).joined(separator: " or ")) and the track appears here."
            )
        case .nothingPlaying, .none:
            IslandEmptyState(
                systemImage: "music.note",
                title: "Nothing playing",
                message: "Press play in your music app."
            )
        }
    }
}
