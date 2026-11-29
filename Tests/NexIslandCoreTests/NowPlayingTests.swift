import Foundation
import XCTest
@testable import NexIslandCore

final class NowPlayingTests: XCTestCase {

    private let reading = Date(timeIntervalSince1970: 1_764_000_000)

    private func track(
        _ source: MusicSource = .appleMusic,
        id: String = "A",
        state: PlaybackState = .playing,
        position: TimeInterval = 60,
        duration: TimeInterval = 200,
        capturedAt: Date? = nil
    ) -> NowPlaying {
        NowPlaying(
            source: source,
            trackID: id,
            title: "Track \(id)",
            artist: "Artist",
            album: "Album",
            duration: duration,
            position: position,
            capturedAt: capturedAt ?? reading,
            state: state
        )
    }

    // MARK: Extrapolation

    func testPlayingTracksAdvanceWithTheClock() {
        let playing = track(position: 60)
        XCTAssertEqual(playing.elapsed(at: reading.addingTimeInterval(30)), 90, accuracy: 0.001)
        XCTAssertEqual(playing.remaining(at: reading.addingTimeInterval(30)), 110, accuracy: 0.001)
    }

    func testPausedTracksStayPut() {
        let paused = track(state: .paused, position: 60)
        XCTAssertEqual(paused.elapsed(at: reading.addingTimeInterval(600)), 60, accuracy: 0.001)
    }

    func testElapsedNeverRunsPastTheEnd() {
        let nearlyDone = track(position: 195, duration: 200)
        XCTAssertEqual(nearlyDone.elapsed(at: reading.addingTimeInterval(60)), 200, accuracy: 0.001)
        XCTAssertEqual(nearlyDone.progress(at: reading.addingTimeInterval(60)), 1, accuracy: 0.001)
    }

    func testAStreamWithNoLengthReportsNoProgress() {
        let stream = track(position: 10, duration: 0)
        XCTAssertEqual(stream.progress(at: reading.addingTimeInterval(5)), 0)
        XCTAssertEqual(stream.elapsed(at: reading.addingTimeInterval(5)), 15, accuracy: 0.001)
    }

    func testAClockThatRunsBackwardsDoesNotRewindTheTrack() {
        let playing = track(position: 60)
        XCTAssertEqual(playing.elapsed(at: reading.addingTimeInterval(-30)), 60, accuracy: 0.001)
    }

    func testSubtitleSkipsMissingParts() {
        var value = track()
        XCTAssertEqual(value.subtitle, "Artist — Album")
        value.album = ""
        XCTAssertEqual(value.subtitle, "Artist")
        value.artist = ""
        XCTAssertEqual(value.subtitle, "")
    }

    // MARK: Selection

    func testPlayingBeatsPaused() {
        let paused = track(.appleMusic, state: .paused)
        let playing = track(.spotify, state: .playing)

        XCTAssertEqual(
            NowPlayingSelection.choose([paused, playing], lastActive: .appleMusic)?.source,
            .spotify
        )
    }

    func testBetweenTwoPlayingTheLastActivePlayerWins() {
        let music = track(.appleMusic, capturedAt: reading.addingTimeInterval(10))
        let spotify = track(.spotify, capturedAt: reading)

        XCTAssertEqual(NowPlayingSelection.choose([music, spotify], lastActive: .spotify)?.source, .spotify)
    }

    func testWithNoHistoryTheMostRecentReadingWins() {
        let older = track(.appleMusic, capturedAt: reading)
        let newer = track(.spotify, capturedAt: reading.addingTimeInterval(10))

        XCTAssertEqual(NowPlayingSelection.choose([older, newer], lastActive: nil)?.source, .spotify)
    }

    func testStoppedPlayersAreNeverShown() {
        let stopped = track(state: .stopped)
        XCTAssertNil(NowPlayingSelection.choose([stopped], lastActive: .appleMusic))
        XCTAssertNil(NowPlayingSelection.choose([], lastActive: nil))
    }
}
