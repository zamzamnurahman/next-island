import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandMusic

@MainActor
final class MusicModuleTests: XCTestCase {

    private func track(_ source: MusicSource, state: PlaybackState = .playing, title: String = "Song") -> NowPlaying {
        NowPlaying(source: source, trackID: title, title: title, artist: "Artist", duration: 200, position: 10, state: state)
    }

    // MARK: Following playback

    func testABroadcastPutsTheTrackOnScreen() {
        let music = StubMusicProvider(.appleMusic, status: .stopped)
        let viewModel = MusicViewModel(providers: [music])
        XCTAssertNil(viewModel.nowPlaying)

        music.broadcast(track(.appleMusic))
        XCTAssertEqual(viewModel.nowPlaying?.title, "Song")
        XCTAssertEqual(viewModel.lastActiveSource, .appleMusic)
    }

    func testWhenBothPlayTheOneThatStartedLastIsShown() {
        let music = StubMusicProvider(.appleMusic)
        let spotify = StubMusicProvider(.spotify)
        let viewModel = MusicViewModel(providers: [music, spotify])

        music.broadcast(track(.appleMusic, title: "From Music"))
        spotify.broadcast(track(.spotify, title: "From Spotify"))
        XCTAssertEqual(viewModel.nowPlaying?.title, "From Spotify")
    }

    func testPausingOnePlayerHandsTheIslandToTheOneStillPlaying() {
        let music = StubMusicProvider(.appleMusic)
        let spotify = StubMusicProvider(.spotify)
        let viewModel = MusicViewModel(providers: [music, spotify])

        music.broadcast(track(.appleMusic, title: "Music"))
        spotify.broadcast(track(.spotify, title: "Spotify"))
        spotify.broadcast(track(.spotify, state: .paused, title: "Spotify"))

        XCTAssertEqual(viewModel.nowPlaying?.source, .appleMusic)
    }

    func testStoppingClearsTheIsland() {
        let music = StubMusicProvider(.appleMusic)
        let viewModel = MusicViewModel(providers: [music])
        music.broadcast(track(.appleMusic))
        music.broadcast(nil)
        XCTAssertNil(viewModel.nowPlaying)
        XCTAssertEqual(viewModel.idleReason, .nothingPlaying)
    }

    // MARK: Commands

    func testCommandsGoToThePlayerOnScreen() async {
        let music = StubMusicProvider(.appleMusic)
        let spotify = StubMusicProvider(.spotify)
        let viewModel = MusicViewModel(providers: [music, spotify])
        spotify.broadcast(track(.spotify))

        await viewModel.perform(.nextTrack)
        await viewModel.perform(.playPause)

        XCTAssertEqual(spotify.commands, [.nextTrack, .playPause])
        XCTAssertTrue(music.commands.isEmpty)
        XCTAssertEqual(viewModel.nowPlaying?.state, .paused)
    }

    func testCommandsWithNothingOnScreenDoNothing() async {
        let music = StubMusicProvider(.appleMusic, status: .stopped)
        let viewModel = MusicViewModel(providers: [music])
        await viewModel.perform(.playPause)
        XCTAssertTrue(music.commands.isEmpty)
    }

    // MARK: Permission

    func testOpeningTheDashboardNeverPrompts() async {
        let music = StubMusicProvider(.appleMusic, automation: .notDetermined)
        let viewModel = MusicViewModel(providers: [music])

        await viewModel.refresh()
        XCTAssertEqual(music.refreshes, [false])
    }

    func testConnectIsTheOneRefreshAllowedToPrompt() async {
        let music = StubMusicProvider(.appleMusic, automation: .notDetermined)
        let viewModel = MusicViewModel(providers: [music])
        music.broadcast(track(.appleMusic))
        XCTAssertTrue(viewModel.needsConnection)

        await viewModel.connect()

        XCTAssertEqual(music.refreshes.last, true)
        XCTAssertFalse(viewModel.needsConnection)
        XCTAssertFalse(viewModel.isConnecting)
    }

    func testDeniedAutomationDisablesTheControls() async {
        let music = StubMusicProvider(.appleMusic, automation: .notDetermined)
        music.automationAfterPrompt = .denied
        let viewModel = MusicViewModel(providers: [music])
        music.broadcast(track(.appleMusic))

        await viewModel.connect()
        XCTAssertTrue(viewModel.controlsDenied)
        XCTAssertNotNil(viewModel.nowPlaying, "Denying control is not the same as the music having stopped")
    }

    // MARK: Idle reasons

    func testIdleReasons() {
        XCTAssertEqual(
            MusicViewModel(providers: [StubMusicProvider(.appleMusic, status: .notInstalled)]).idleReason,
            .noPlayerInstalled
        )
        XCTAssertEqual(
            MusicViewModel(providers: [
                StubMusicProvider(.appleMusic, status: .notRunning),
                StubMusicProvider(.spotify, status: .notInstalled)
            ]).idleReason,
            .noPlayerRunning(installed: [.appleMusic])
        )
        XCTAssertEqual(
            MusicViewModel(providers: [StubMusicProvider(.spotify, status: .stopped)]).idleReason,
            .nothingPlaying
        )
    }

    // MARK: Module surface

    func testTheCompactAccessoryOnlyShowsWhilePlaying() {
        let music = StubMusicProvider(.appleMusic)
        let module = MusicModule(providers: [music])
        XCTAssertNil(module.compactAccessory())

        music.broadcast(track(.appleMusic))
        XCTAssertNotNil(module.compactAccessory())

        music.broadcast(track(.appleMusic, state: .paused))
        XCTAssertNil(module.compactAccessory(), "Paused music is not news")
    }

    func testTrackTimeFormatting() {
        XCTAssertEqual(TimeInterval(187).trackTimeLabel, "3:07")
        XCTAssertEqual(TimeInterval(3765).trackTimeLabel, "1:02:45")
        XCTAssertEqual(TimeInterval(-5).trackTimeLabel, "0:00")
    }
}
