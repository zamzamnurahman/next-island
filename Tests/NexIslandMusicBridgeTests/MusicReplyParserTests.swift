import AppKit
import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandMusicBridge

final class MusicReplyParserTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_764_000_000)

    // MARK: AppleScript replies

    func testParsesAnAppleMusicStatusReply() throws {
        let reply = AppleScriptValue.list([
            .string("playing"), .string("4F3A1B2C3D4E5F60"), .string("Clair de Lune"),
            .string("Debussy"), .string("Suite bergamasque"), .number(301.5), .number(42.25), .string("")
        ])

        guard case .track(let track, let artworkURL) = try XCTUnwrap(
            MusicReplyParser.parseStatus(reply, source: .appleMusic, capturedAt: now)
        ) else { return XCTFail("Expected a track") }

        XCTAssertEqual(track.title, "Clair de Lune")
        XCTAssertEqual(track.artist, "Debussy")
        XCTAssertEqual(track.album, "Suite bergamasque")
        XCTAssertEqual(track.trackID, "4F3A1B2C3D4E5F60")
        XCTAssertEqual(track.duration, 301.5, accuracy: 0.001)
        XCTAssertEqual(track.position, 42.25, accuracy: 0.001)
        XCTAssertEqual(track.state, .playing)
        XCTAssertNil(artworkURL)
    }

    func testParsesASpotifyStatusReplyWithArtwork() throws {
        let reply = AppleScriptValue.list([
            .string("paused"), .string("spotify:track:abc"), .string("Song"),
            .string("Band"), .string("Record"), .number(180), .number(12), .string("https://i.scdn.co/image/xyz")
        ])

        guard case .track(let track, let artworkURL) = try XCTUnwrap(
            MusicReplyParser.parseStatus(reply, source: .spotify, capturedAt: now)
        ) else { return XCTFail("Expected a track") }

        XCTAssertEqual(track.state, .paused)
        XCTAssertEqual(artworkURL?.absoluteString, "https://i.scdn.co/image/xyz")
    }

    func testAStoppedReplyIsReportedAsStopped() {
        XCTAssertEqual(
            MusicReplyParser.parseStatus(.list([.string("stopped")]), source: .appleMusic, capturedAt: now),
            .stopped
        )
    }

    func testLocaleFormattedNumbersStillParse() throws {
        // A machine set to a comma-decimal locale may hand numbers back as text.
        let reply = AppleScriptValue.list([
            .string("playing"), .string("id"), .string("Title"), .string(""), .string(""),
            .string("245,5"), .string("10,25"), .string("")
        ])

        guard case .track(let track, _) = try XCTUnwrap(
            MusicReplyParser.parseStatus(reply, source: .appleMusic, capturedAt: now)
        ) else { return XCTFail("Expected a track") }

        XCTAssertEqual(track.duration, 245.5, accuracy: 0.001)
        XCTAssertEqual(track.position, 10.25, accuracy: 0.001)
    }

    func testSeekingStatesCountAsPlaying() {
        XCTAssertEqual(MusicReplyParser.playbackState(from: "fast forwarding"), .playing)
        XCTAssertEqual(MusicReplyParser.playbackState(from: "rewinding"), .playing)
        XCTAssertEqual(MusicReplyParser.playbackState(from: "Paused"), .paused)
        XCTAssertEqual(MusicReplyParser.playbackState(from: "anything else"), .stopped)
    }

    func testMalformedRepliesAreRejected() {
        XCTAssertNil(MusicReplyParser.parseStatus(.string("playing"), source: .appleMusic, capturedAt: now))
        XCTAssertNil(MusicReplyParser.parseStatus(.list([.string("playing"), .string("x")]), source: .appleMusic, capturedAt: now))
        XCTAssertNil(MusicReplyParser.parseStatus(.list([]), source: .appleMusic, capturedAt: now))
    }

    // MARK: Broadcasts

    func testParsesASpotifyBroadcastIncludingPosition() throws {
        let userInfo: [AnyHashable: Any] = [
            "Player State": "Playing",
            "Name": "Song",
            "Artist": "Band",
            "Album": "Record",
            "Track ID": "spotify:track:abc",
            "Duration": 180_000,
            "Playback Position": 33.5
        ]

        guard case .track(let track, _) = try XCTUnwrap(
            MusicReplyParser.parseNotification(userInfo, source: .spotify, previous: nil, receivedAt: now)
        ) else { return XCTFail("Expected a track") }

        XCTAssertEqual(track.duration, 180, accuracy: 0.001)
        XCTAssertEqual(track.position, 33.5, accuracy: 0.001)
        XCTAssertEqual(track.trackID, "spotify:track:abc")
    }

    func testAppleMusicPersistentIDIsNormalisedToTheAppleScriptForm() {
        // The broadcast sends a signed integer; AppleScript sends hex.
        XCTAssertEqual(MusicReplyParser.appleMusicPersistentID(NSNumber(value: Int64(255))), "00000000000000FF")
        XCTAssertEqual(MusicReplyParser.appleMusicPersistentID(NSNumber(value: Int64(-1))), "FFFFFFFFFFFFFFFF")
        XCTAssertEqual(MusicReplyParser.appleMusicPersistentID("ab12"), "AB12")
    }

    func testAnAppleMusicBroadcastResumesTheSameTrackWhereItPaused() throws {
        let previous = NowPlaying(
            source: .appleMusic,
            trackID: "00000000000000FF",
            title: "Song",
            duration: 200,
            position: 90,
            capturedAt: now.addingTimeInterval(-600),
            state: .paused,
            artworkData: Data([1, 2, 3])
        )
        let userInfo: [AnyHashable: Any] = [
            "Player State": "Playing",
            "Name": "Song",
            "PersistentID": NSNumber(value: Int64(255)),
            "Total Time": 200_000
        ]

        guard case .track(let track, _) = try XCTUnwrap(
            MusicReplyParser.parseNotification(userInfo, source: .appleMusic, previous: previous, receivedAt: now)
        ) else { return XCTFail("Expected a track") }

        XCTAssertEqual(track.position, 90, accuracy: 0.001, "Resuming must not jump back to the start")
        XCTAssertEqual(track.artworkData, Data([1, 2, 3]), "Artwork never travels in the broadcast, so it is kept")
    }

    func testAnAppleMusicBroadcastForANewTrackStartsAtZeroWithoutStaleArtwork() throws {
        let previous = NowPlaying(
            source: .appleMusic, trackID: "OLD", title: "Old", position: 150,
            capturedAt: now, artworkData: Data([9])
        )
        let userInfo: [AnyHashable: Any] = [
            "Player State": "Playing", "Name": "New", "PersistentID": NSNumber(value: Int64(16))
        ]

        guard case .track(let track, _) = try XCTUnwrap(
            MusicReplyParser.parseNotification(userInfo, source: .appleMusic, previous: previous, receivedAt: now)
        ) else { return XCTFail("Expected a track") }

        XCTAssertEqual(track.position, 0)
        XCTAssertNil(track.artworkData)
    }

    func testAStoppedBroadcastIsReportedAsStopped() {
        XCTAssertEqual(
            MusicReplyParser.parseNotification(["Player State": "Stopped"], source: .appleMusic, previous: nil, receivedAt: now),
            .stopped
        )
    }

    func testABroadcastWithoutAStateIsIgnored() {
        XCTAssertNil(MusicReplyParser.parseNotification(["Name": "x"], source: .spotify, previous: nil, receivedAt: now))
    }

    // MARK: Descriptor conversion

    func testDescriptorConversionCoversTheTypesTheScriptsReturn() {
        let list = NSAppleEventDescriptor.list()
        list.insert(NSAppleEventDescriptor(string: "playing"), at: 1)
        list.insert(NSAppleEventDescriptor(double: 12.5), at: 2)
        list.insert(NSAppleEventDescriptor(boolean: true), at: 3)
        list.insert(NSAppleEventDescriptor(int32: 7), at: 4)

        XCTAssertEqual(
            AppleScriptRunner.convert(list),
            .list([.string("playing"), .number(12.5), .boolean(true), .number(7)])
        )
        XCTAssertEqual(AppleScriptRunner.convert(NSAppleEventDescriptor.list()), .list([]))
    }

    func testFourCharCodes() {
        XCTAssertEqual(AppleScriptRunner.fourCharCode("list"), 0x6C69_7374)
        XCTAssertEqual(AppleScriptRunner.fourCharCode("****"), 0x2A2A_2A2A)
    }

    func testAScriptThatFailsReportsItsErrorNumber() async {
        let outcome = await AppleScriptRunner().run(#"error "boom" number -1743"#)
        XCTAssertTrue(outcome.isPermissionDenied)
    }

    func testAPlainScriptRunsOffTheMainThreadAndReturnsAValue() async {
        let outcome = await AppleScriptRunner().run("return {1, \"two\"}")
        XCTAssertEqual(outcome, .success(.list([.number(1), .string("two")])))
    }
}
