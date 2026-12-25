import AppKit
import Foundation
import Observation

/// Lightweight media monitor & controller for Apple Music and Spotify using public
/// DistributedNotificationCenter events and AppleEvents (no private MediaRemote APIs).
@MainActor
@Observable
final class MediaMonitor {
    enum Player: String, Equatable, Sendable {
        case music = "Music"
        case spotify = "Spotify"

        var bundleIdentifier: String {
            switch self {
            case .music: "com.apple.Music"
            case .spotify: "com.spotify.client"
            }
        }

        var symbolName: String {
            switch self {
            case .music: "music.note"
            case .spotify: "dot.radiowaves.left.and.right"
            }
        }
    }

    struct NowPlaying: Equatable {
        let player: Player
        let title: String
        let artist: String
        let album: String
        var isPlaying: Bool
        var duration: TimeInterval
        var position: TimeInterval
        var artwork: NSImage?

        var trackKey: String {
            "\(player.rawValue)|\(title)|\(artist)|\(album)"
        }

        static func == (lhs: NowPlaying, rhs: NowPlaying) -> Bool {
            lhs.player == rhs.player
                && lhs.title == rhs.title
                && lhs.artist == rhs.artist
                && lhs.album == rhs.album
                && lhs.isPlaying == rhs.isPlaying
                && Int(lhs.duration) == Int(rhs.duration)
                && Int(lhs.position) == Int(rhs.position)
                && (lhs.artwork != nil) == (rhs.artwork != nil)
        }
    }

    private struct FetchedDetails: Sendable {
        let title: String
        let artist: String
        let album: String
        let isPlaying: Bool
        let duration: TimeInterval
        let position: TimeInterval
        let artworkData: Data?
    }

    private static let queryCooldown: Duration = .seconds(10)
    private static let maxArtworkCacheEntries = 12

    private(set) var current: NowPlaying?
    private(set) var displayPosition: TimeInterval = 0

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onTrackToast: ((NowPlaying) -> Void)?

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var workspaceObserver: NSObjectProtocol?
    @ObservationIgnored private var lastQueryAt: ContinuousClock.Instant?
    @ObservationIgnored private var isQuerying = false
    @ObservationIgnored private var isPanelExpanded = false
    @ObservationIgnored private var positionSyncedAt: Date?
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var artworkCache: [String: NSImage] = [:]
    @ObservationIgnored private var artworkCacheOrder: [String] = []
    @ObservationIgnored private var artworkFetchID = 0

    init() {
        observeDistributedNotifications()
        observeAppTermination()
    }

    /// Runs the 1s progress ticker ONLY while the panel is expanded and playback is active.
    func setPanelExpanded(_ expanded: Bool) {
        guard expanded != isPanelExpanded else { return }
        isPanelExpanded = expanded
        if expanded {
            refreshRunningPlayerIfNeeded()
            syncDisplayPosition()
            startProgressTickerIfNeeded()
        } else {
            stopProgressTicker()
        }
    }

    /// Queries an already-running Music or Spotify app when the notch opens.
    func refreshRunningPlayerIfNeeded() {
        if let active = current, !Self.isRunning(active.player) {
            current = nil
            displayPosition = 0
            stopProgressTicker()
            onChange?()
        }
        guard !isQuerying else { return }
        if current != nil {
            if let last = lastQueryAt, ContinuousClock.now - last < Self.queryCooldown {
                return
            }
        } else if let last = lastQueryAt, ContinuousClock.now - last < Self.queryCooldown {
            return
        }

        let candidate: Player? = if Self.isRunning(.spotify) {
            .spotify
        } else if Self.isRunning(.music) {
            .music
        } else {
            nil
        }
        guard let player = candidate else { return }

        isQuerying = true
        lastQueryAt = .now
        let cachedKeys = Set(artworkCache.keys)
        Task { [weak self] in
            let fetched = await Self.fetchCurrentTrack(for: player, skipArtworkForKeys: cachedKeys)
            guard let self else { return }
            self.isQuerying = false
            guard let fetched else { return }
            let key = "\(player.rawValue)|\(fetched.title)|\(fetched.artist)|\(fetched.album)"
            let art = self.resolveArtwork(data: fetched.artworkData, key: key)
            let updated = NowPlaying(
                player: player,
                title: fetched.title,
                artist: fetched.artist,
                album: fetched.album,
                isPlaying: fetched.isPlaying,
                duration: fetched.duration,
                position: fetched.position,
                artwork: art
            )
            let changed = self.current != updated
            self.current = updated
            self.positionSyncedAt = Date()
            self.syncDisplayPosition()
            self.startProgressTickerIfNeeded()
            if changed {
                self.onChange?()
            }
        }
    }

    func playPause() {
        guard var track = current, Self.isRunning(track.player) else { return }
        syncDisplayPosition()
        track.position = displayPosition
        track.isPlaying.toggle()
        current = track
        positionSyncedAt = Date()
        startProgressTickerIfNeeded()
        onChange?()
        sendCommand("playpause", to: track.player)
    }

    func nextTrack() {
        guard let track = current, Self.isRunning(track.player) else { return }
        sendCommand("next track", to: track.player)
    }

    func previousTrack() {
        guard let track = current, Self.isRunning(track.player) else { return }
        sendCommand("previous track", to: track.player)
    }

    func openActivePlayer() {
        guard let player = current?.player else { return }
        launchPlayer(player)
    }

    func launchPlayer(_ player: Player) {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleIdentifier).first {
            app.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleIdentifier) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func shutdown() {
        stopProgressTicker()
        let center = DistributedNotificationCenter.default()
        for token in observers {
            center.removeObserver(token)
        }
        observers.removeAll()
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
            self.workspaceObserver = nil
        }
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds.rounded(.down)), 0)
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }

    // MARK: - Observers

    private func observeDistributedNotifications() {
        let center = DistributedNotificationCenter.default()
        let mappings: [(String, Player)] = [
            ("com.apple.Music.playerInfo", .music),
            ("com.spotify.client.PlaybackStateChanged", .spotify),
        ]

        for (name, player) in mappings {
            let token = center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] note in
                let info = note.userInfo
                let title = info?["Name"] as? String ?? ""
                let artist = info?["Artist"] as? String ?? ""
                let album = info?["Album"] as? String ?? ""
                let state = info?["Player State"] as? String ?? ""
                let totalMs = (info?["Total Time"] as? NSNumber)?.doubleValue
                let durationSec = (info?["Duration"] as? NSNumber)?.doubleValue
                let positionSec = (info?["Playback Position"] as? NSNumber)?.doubleValue
                let parsedDuration: TimeInterval? = if let totalMs, totalMs > 0 {
                    totalMs / 1000.0
                } else if let durationSec, durationSec > 0 {
                    durationSec > 1000 ? durationSec / 1000.0 : durationSec
                } else {
                    nil
                }
                MainActor.assumeIsolated {
                    self?.handleNotification(
                        player: player,
                        title: title,
                        artist: artist,
                        album: album,
                        state: state,
                        duration: parsedDuration,
                        position: positionSec
                    )
                }
            }
            observers.append(token)
        }
    }

    private func observeAppTermination() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let self, let bundleID, let current = self.current,
                      current.player.bundleIdentifier == bundleID else { return }
                self.current = nil
                self.displayPosition = 0
                self.stopProgressTicker()
                self.onChange?()
            }
        }
    }

    private func handleNotification(
        player: Player,
        title: String,
        artist: String,
        album: String,
        state: String,
        duration: TimeInterval?,
        position: TimeInterval?
    ) {
        if state == "Stopped" || title.isEmpty {
            if current?.player == player {
                current = nil
                displayPosition = 0
                stopProgressTicker()
                onChange?()
            }
            return
        }

        let prev = current
        let key = "\(player.rawValue)|\(title)|\(artist)|\(album)"
        let sameTrack = prev?.trackKey == key
        let cachedArt = artworkCache[key] ?? (sameTrack ? prev?.artwork : nil)
        let effectiveDuration = duration ?? (sameTrack ? prev?.duration ?? 0 : 0)
        let effectivePosition = position ?? (sameTrack ? (prev?.position ?? 0) : 0)

        let updated = NowPlaying(
            player: player,
            title: title,
            artist: artist,
            album: album,
            isPlaying: state == "Playing",
            duration: effectiveDuration,
            position: effectivePosition,
            artwork: cachedArt
        )

        current = updated
        positionSyncedAt = Date()
        syncDisplayPosition()
        startProgressTickerIfNeeded()
        onChange?()

        if !sameTrack, updated.isPlaying {
            onTrackToast?(updated)
        }

        if !sameTrack || cachedArt == nil || effectiveDuration <= 0 {
            fetchTrackEnrichment(for: player, key: key, needsArtwork: cachedArt == nil)
        }
    }

    private func fetchTrackEnrichment(for player: Player, key: String, needsArtwork: Bool) {
        artworkFetchID += 1
        let fetchID = artworkFetchID
        let skipKeys: Set<String> = needsArtwork ? [] : [key]
        Task { [weak self] in
            let fetched = await Self.fetchCurrentTrack(for: player, skipArtworkForKeys: skipKeys)
            guard let self, fetchID == self.artworkFetchID, let fetched else { return }
            let fetchedKey = "\(player.rawValue)|\(fetched.title)|\(fetched.artist)|\(fetched.album)"
            guard fetchedKey == key, var active = self.current, active.trackKey == key else { return }

            let art = self.resolveArtwork(data: fetched.artworkData, key: key)
            if let art { active.artwork = art }
            if fetched.duration > 0 { active.duration = fetched.duration }
            active.position = fetched.position
            active.isPlaying = fetched.isPlaying
            self.current = active
            self.positionSyncedAt = Date()
            self.syncDisplayPosition()
            self.startProgressTickerIfNeeded()
            self.onChange?()
        }
    }

    // MARK: - Progress Ticker (only while expanded & playing)

    private func startProgressTickerIfNeeded() {
        guard isPanelExpanded, let track = current, track.isPlaying, track.duration > 0 else {
            stopProgressTicker()
            return
        }
        guard progressTask == nil else { return }

        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.isPanelExpanded else { return }
                guard let active = self.current, active.isPlaying else {
                    self.stopProgressTicker()
                    return
                }
                self.syncDisplayPosition()
            }
        }
    }

    private func stopProgressTicker() {
        progressTask?.cancel()
        progressTask = nil
    }

    private func syncDisplayPosition() {
        guard let track = current else {
            displayPosition = 0
            return
        }
        let elapsed = (track.isPlaying && positionSyncedAt != nil)
            ? max(0, Date().timeIntervalSince(positionSyncedAt!))
            : 0
        let pos = track.position + elapsed
        displayPosition = track.duration > 0 ? min(pos, track.duration) : pos
    }

    // MARK: - Artwork Cache

    private func resolveArtwork(data: Data?, key: String) -> NSImage? {
        if let cached = artworkCache[key] {
            return cached
        }
        guard let data, let image = NSImage(data: data) else { return nil }
        artworkCache[key] = image
        artworkCacheOrder.append(key)
        while artworkCacheOrder.count > Self.maxArtworkCacheEntries {
            let oldest = artworkCacheOrder.removeFirst()
            artworkCache.removeValue(forKey: oldest)
        }
        return image
    }

    // MARK: - AppleEvents (non-blocking)

    private func sendCommand(_ command: String, to player: Player) {
        let script = "tell application id \"\(player.bundleIdentifier)\" to \(command)"
        DispatchQueue.global(qos: .userInitiated).async {
            _ = Self.runOsascript(script)
        }
    }

    private static func isRunning(_ player: Player) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleIdentifier).isEmpty
    }

    private static func fetchCurrentTrack(for player: Player, skipArtworkForKeys: Set<String>) async -> FetchedDetails? {
        let bundleID = player.bundleIdentifier
        let tmpArtPath = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("mininotch_art_\(UUID().uuidString).dat")
            .path

        let script: String
        switch player {
        case .spotify:
            script = """
            tell application id "\(bundleID)"
                set pState to (player state as string)
                if pState is "stopped" then return ""
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to (duration of current track) / 1000.0
                set tPos to player position
                set tArt to ""
                try
                    set tArt to artwork url of current track
                end try
                return pState & "\t" & tName & "\t" & tArtist & "\t" & tAlbum & "\t" & (tDur as string) & "\t" & (tPos as string) & "\t" & tArt
            end tell
            """
        case .music:
            script = """
            tell application id "\(bundleID)"
                set pState to (player state as string)
                if pState is "stopped" then return ""
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                set wroteArt to "0"
                try
                    set artData to raw data of artwork 1 of current track
                    set fRef to open for access POSIX file "\(tmpArtPath)" with write permission
                    set eof of fRef to 0
                    write artData to fRef
                    close access fRef
                    set wroteArt to "1"
                on error
                    try
                        close access POSIX file "\(tmpArtPath)"
                    end try
                end try
                return pState & "\t" & tName & "\t" & tArtist & "\t" & tAlbum & "\t" & (tDur as string) & "\t" & (tPos as string) & "\t" & wroteArt
            end tell
            """
        }

        let raw = await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: runOsascript(script))
            }
        }

        defer {
            try? FileManager.default.removeItem(atPath: tmpArtPath)
        }

        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }

        let parts = trimmed.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 6 else { return nil }

        let state = parts[0].lowercased()
        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        guard !title.isEmpty else { return nil }

        let duration = parseLocaleNumber(parts[4]) ?? 0
        let position = parseLocaleNumber(parts[5]) ?? 0
        let trackKey = "\(player.rawValue)|\(title)|\(artist)|\(album)"

        var artData: Data?
        if !skipArtworkForKeys.contains(trackKey), parts.count >= 7 {
            let artToken = parts[6]
            if player == .spotify, let url = URL(string: artToken), url.scheme == "https" {
                artData = try? await URLSession.shared.data(from: url).0
            } else if player == .music, artToken == "1" {
                artData = try? Data(contentsOf: URL(fileURLWithPath: tmpArtPath))
            }
        }

        return FetchedDetails(
            title: title,
            artist: artist,
            album: album,
            isPlaying: state == "playing",
            duration: max(duration, 0),
            position: max(position, 0),
            artworkData: artData
        )
    }

    nonisolated private static func parseLocaleNumber(_ text: String) -> TimeInterval? {
        let normalized = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
        return TimeInterval(normalized)
    }

    nonisolated private static func runOsascript(_ script: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
