import AppKit
import Foundation
import NexIslandCore

/// `MusicProviding` for Apple Music and Spotify.
///
/// ## Two channels, on purpose
/// - **Passive.** Both players broadcast a distributed notification whenever
///   playback changes, carrying the track and the state. Listening needs no
///   permission, so the island follows playback from the moment it launches.
/// - **Active.** Artwork, an exact position and the playback controls need
///   Apple Events, which macOS gates behind an Automation consent prompt.
///
/// The active channel is only used once permission is already granted, or when
/// the user does something that needs it — presses a control, or asks to
/// connect. NexIsland never prompts at launch, for the same reason it never
/// asks for calendar or notification access at launch.
@MainActor
public final class ScriptingMusicProvider: NSObject, MusicProviding {

    public var source: MusicSource { dialect.source }
    public private(set) var status: MusicProviderStatus = .notRunning
    public private(set) var nowPlaying: NowPlaying?
    public private(set) var automation: AutomationPermission = .unknown

    private let dialect: MusicPlayerDialect
    private let runner: AppleScriptRunner
    private let session: URLSession
    private var changeHandler: (@MainActor (MusicSource) -> Void)?
    private var artworkCache: (trackID: String, data: Data?)?
    private var isRefreshing = false
    private var pendingRefresh: Bool?

    // MARK: Factories

    public static func appleMusic(runner: AppleScriptRunner = AppleScriptRunner()) -> ScriptingMusicProvider {
        ScriptingMusicProvider(dialect: .appleMusic, runner: runner)
    }

    public static func spotify(runner: AppleScriptRunner = AppleScriptRunner()) -> ScriptingMusicProvider {
        ScriptingMusicProvider(dialect: .spotify, runner: runner)
    }

    init(dialect: MusicPlayerDialect, runner: AppleScriptRunner, session: URLSession = .shared) {
        self.dialect = dialect
        self.runner = runner
        self.session = session
        super.init()

        status = isInstalled ? (isRunning ? .stopped : .notRunning) : .notInstalled

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(playerBroadcast(_:)),
            name: Notification.Name(dialect.changeNotification),
            object: nil
        )

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self,
            selector: #selector(applicationLifecycleChanged(_:)),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil
        )
        workspace.addObserver(
            self,
            selector: #selector(applicationLifecycleChanged(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
    }

    // MARK: State

    public var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: dialect.source.bundleIdentifier) != nil
    }

    /// Checked before every script: telling an app that is not running to do
    /// something *launches* it, which is the last thing a status read should do.
    private var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: dialect.source.bundleIdentifier).isEmpty
    }

    // MARK: MusicProviding

    public func observeChanges(_ handler: @escaping @MainActor (MusicSource) -> Void) {
        changeHandler = handler
    }

    public func refresh(allowPrompt: Bool) async {
        // Coalesce: a burst of broadcasts must not queue a burst of scripts.
        if isRefreshing {
            pendingRefresh = (pendingRefresh ?? false) || allowPrompt
            return
        }

        isRefreshing = true
        var prompt = allowPrompt
        while true {
            await performRefresh(allowPrompt: prompt)
            guard let next = pendingRefresh else { break }
            pendingRefresh = nil
            prompt = next
        }
        isRefreshing = false
    }

    public func perform(_ command: MusicCommand) async {
        guard isRunning, let script = dialect.commandScripts[command] else { return }

        let outcome = await runner.run(script)
        if outcome.isPermissionDenied {
            automation = .denied
        } else if case .success = outcome {
            automation = .granted
        }

        // The player will broadcast the change too, but reading straight back
        // keeps the controls feeling immediate.
        await refresh(allowPrompt: false)
        changeHandler?(source)
    }

    // MARK: Refreshing

    private func performRefresh(allowPrompt: Bool) async {
        guard isInstalled else {
            status = .notInstalled
            nowPlaying = nil
            return
        }
        guard isRunning else {
            status = .notRunning
            nowPlaying = nil
            automation = .unknown
            return
        }

        automation = await runner.automationPermission(for: dialect.source.bundleIdentifier)

        // Without permission, and without the user asking for it, the passive
        // broadcast is all there is. Whatever it last said stands.
        guard automation == .granted || allowPrompt else {
            if nowPlaying == nil { status = .stopped }
            return
        }

        let outcome = await runner.run(dialect.statusScript)

        switch outcome {
        case .failure where outcome.isPermissionDenied:
            automation = .denied
            // Keep the passive reading: denying control is not the same as
            // the music having stopped.

        case .failure where outcome.isAppUnavailable:
            status = .notRunning
            nowPlaying = nil

        case .failure(_, let message):
            IslandLog.app.error("\(self.dialect.source.title, privacy: .public) status read failed: \(message, privacy: .public)")
            if nowPlaying == nil { status = .failed(message) }

        case .success(let reply):
            automation = .granted
            await apply(MusicReplyParser.parseStatus(reply, source: dialect.source, capturedAt: Date()))
        }
    }

    private func apply(_ report: ParsedPlayerReport?) async {
        switch report {
        case .none:
            status = .failed("The player sent an unexpected reply.")
        case .stopped:
            status = .stopped
            nowPlaying = nil
        case .track(var track, let artworkURL):
            track.artworkData = await artwork(for: track, url: artworkURL)
            nowPlaying = track
            status = .active
        }
    }

    /// Fetched once per track and cached, so a progress update or a pause
    /// never re-downloads the cover.
    private func artwork(for track: NowPlaying, url: URL?) async -> Data? {
        if let cached = artworkCache, cached.trackID == track.trackID {
            return cached.data
        }

        var data: Data?
        if let artworkScript = dialect.artworkScript, automation == .granted {
            if case .success(.data(let bytes)) = await runner.run(artworkScript), !bytes.isEmpty {
                data = bytes
            }
        } else if let url {
            data = try? await session.data(from: url).0
        }

        artworkCache = (track.trackID, data)
        return data
    }

    // MARK: Notifications

    @objc private func playerBroadcast(_ notification: Notification) {
        let report = notification.userInfo.flatMap {
            MusicReplyParser.parseNotification(
                $0,
                source: dialect.source,
                previous: nowPlaying,
                receivedAt: Date()
            )
        }

        switch report {
        case .stopped:
            status = .stopped
            nowPlaying = nil
        case .track(let track, _):
            nowPlaying = track
            status = .active
        case .none:
            break
        }
        changeHandler?(source)

        // With permission already granted, follow up for the parts the
        // broadcast lacks — artwork and an exact position.
        if automation == .granted {
            Task { [weak self] in
                guard let self else { return }
                await self.refresh(allowPrompt: false)
                self.changeHandler?(self.source)
            }
        }
    }

    @objc private func applicationLifecycleChanged(_ notification: Notification) {
        let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard application?.bundleIdentifier == dialect.source.bundleIdentifier else { return }

        Task { [weak self] in
            guard let self else { return }
            await self.refresh(allowPrompt: false)
            self.changeHandler?(self.source)
        }
    }
}
