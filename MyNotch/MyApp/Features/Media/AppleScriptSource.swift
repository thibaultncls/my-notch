import AppKit

/// Source de secours : Spotify et Musique via AppleScript, si MediaRemote ne fonctionne pas.
/// (Deezer n'a pas de dictionnaire AppleScript et n'est donc pas couvert ici.)
///
/// Les scripts s'exécutent sur une file série en arrière-plan : un lecteur lent à répondre,
/// ou la demande d'autorisation Automation, ne gèle jamais l'encoche.
final class AppleScriptSource: MediaSource {
    var onUpdate: ((NowPlayingInfo?) -> Void)?
    var onFailure: (() -> Void)?

    private enum Player: String, CaseIterable {
        case spotify = "com.spotify.client"
        case music = "com.apple.Music"

        nonisolated var appName: String { self == .spotify ? "Spotify" : "Music" }
        var notification: String { self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo" }
        var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
    }

    /// État brut lu par AppleScript (valeurs simples, transmissibles entre files).
    private struct Snapshot: Sendable {
        let title: String
        let artist: String
        let album: String
        let duration: TimeInterval
        let position: TimeInterval
        let isPlaying: Bool
    }

    private let queue = DispatchQueue(label: "MyNotch.AppleScript", qos: .userInitiated)
    private var timer: Timer?
    private var current: Player?
    private var lastTrackKey = ""
    private var artwork: NSImage?
    private var artworkID = 0
    private var isRefreshing = false
    private var needsRefresh = false
    private var isStopped = false

    func start() {
        isStopped = false
        for player in Player.allCases {
            DistributedNotificationCenter.default().addObserver(
                self,
                selector: #selector(playerChanged),
                name: Notification.Name(player.notification),
                object: nil
            )
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    func stop() {
        isStopped = true
        timer?.invalidate()
        timer = nil
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func playerChanged() {
        // Laisse le lecteur finir sa mise à jour avant de l'interroger.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.refresh()
        }
    }

    // MARK: - Lecture de l'état

    private func refresh() {
        guard !isStopped else { return }
        // Une seule lecture à la fois ; on en refait une à la fin si besoin.
        guard !isRefreshing else {
            needsRefresh = true
            return
        }
        isRefreshing = true
        let running = Player.allCases.filter(\.isRunning)

        queue.async { [weak self] in
            let results = running.compactMap { player in
                Self.query(player.appName, millisecondsDuration: player == .spotify).map { (player, $0) }
            }
            DispatchQueue.main.async {
                self?.finishRefresh(results)
            }
        }
    }

    private func finishRefresh(_ results: [(Player, Snapshot)]) {
        isRefreshing = false
        defer {
            if needsRefresh {
                needsRefresh = false
                refresh()
            }
        }
        guard !isStopped else { return }

        // Priorité à l'app qui joue, sinon à la dernière utilisée.
        guard let (player, snapshot) = results.first(where: { $0.1.isPlaying })
            ?? results.first(where: { $0.0 == current })
            ?? results.first
        else {
            current = nil
            onUpdate?(nil)
            return
        }
        current = player

        let trackKey = "\(player.rawValue)|\(snapshot.title)|\(snapshot.artist)|\(snapshot.album)"
        if trackKey != lastTrackKey {
            lastTrackKey = trackKey
            artwork = nil
            artworkID += 1
            loadArtwork(for: player, trackKey: trackKey)
        }

        onUpdate?(NowPlayingInfo(
            title: snapshot.title,
            artist: snapshot.artist,
            album: snapshot.album,
            artwork: artwork,
            artworkID: artworkID,
            duration: snapshot.duration,
            elapsed: snapshot.position,
            timestamp: Date(),
            isPlaying: snapshot.isPlaying,
            bundleID: player.rawValue
        ))
    }

    private nonisolated static func query(_ appName: String, millisecondsDuration: Bool) -> Snapshot? {
        let source = """
        tell application "\(appName)"
            if player state is stopped then return {}
            set t to current track
            return {name of t, artist of t, album of t, duration of t, player position, (player state as string)}
        end tell
        """
        guard let result = run(source), result.numberOfItems >= 6,
              let title = result.atIndex(1)?.stringValue, !title.isEmpty
        else { return nil }

        var duration = result.atIndex(4)?.doubleValue ?? 0
        if millisecondsDuration { duration /= 1000 } // Spotify donne des millisecondes.
        return Snapshot(
            title: title,
            artist: result.atIndex(2)?.stringValue ?? "",
            album: result.atIndex(3)?.stringValue ?? "",
            duration: duration.isFinite ? duration : 0,
            position: result.atIndex(5)?.doubleValue ?? 0,
            isPlaying: result.atIndex(6)?.stringValue == "playing"
        )
    }

    private func loadArtwork(for player: Player, trackKey: String) {
        let appName = player.appName
        queue.async { [weak self] in
            var imageData: Data?
            switch player {
            case .spotify:
                if let urlString = Self.run("tell application \"\(appName)\" to get artwork url of current track")?.stringValue,
                   let url = URL(string: urlString) {
                    imageData = try? Data(contentsOf: url)
                }
            case .music:
                imageData = Self.run("tell application \"\(appName)\" to get raw data of artwork 1 of current track")?.data
            }
            guard let imageData else { return }
            DispatchQueue.main.async {
                guard let self, self.lastTrackKey == trackKey, let image = NSImage(data: imageData) else { return }
                self.artwork = image
                self.artworkID += 1
                self.refresh()
            }
        }
    }

    // MARK: - Commandes

    func send(_ command: MediaCommand) {
        guard let player = current else { return }
        let verb = switch command {
        case .togglePlayPause: "playpause"
        case .next: "next track"
        case .previous: "previous track"
        }
        let source = "tell application \"\(player.appName)\" to \(verb)"
        queue.async { [weak self] in
            Self.run(source)
            DispatchQueue.main.async { self?.playerChanged() }
        }
    }

    func seek(to position: TimeInterval) {
        guard let player = current, position.isFinite else { return }
        let value = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), max(position, 0))
        let source = "tell application \"\(player.appName)\" to set player position to \(value)"
        queue.async { Self.run(source) }
    }

    /// Exécute un script. Chaque instance de NSAppleScript est créée et utilisée sur le même fil.
    @discardableResult
    private nonisolated static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}
