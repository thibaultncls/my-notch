import AppKit

/// Ce qui est en cours de lecture, quelle que soit l'app source.
struct NowPlayingInfo {
    var title: String
    var artist: String
    var album: String
    var artwork: NSImage?
    /// Identifiant qui change avec la pochette (évite de recalculer la couleur).
    var artworkID: Int = 0
    var duration: TimeInterval
    /// Position à l'instant `timestamp`.
    var elapsed: TimeInterval
    var timestamp: Date
    var isPlaying: Bool
    var bundleID: String?

    /// Position estimée à une date donnée.
    func elapsed(at date: Date) -> TimeInterval {
        guard isPlaying else { return min(elapsed, max(duration, elapsed)) }
        let value = elapsed + date.timeIntervalSince(timestamp)
        return duration > 0 ? min(max(value, 0), duration) : max(value, 0)
    }
}

enum MediaCommand {
    case togglePlayPause, next, previous
}

/// Une source d'informations de lecture (MediaRemote ou AppleScript).
protocol MediaSource: AnyObject {
    /// Appelé sur le fil principal à chaque changement (nil : rien ne joue).
    var onUpdate: ((NowPlayingInfo?) -> Void)? { get set }
    /// Appelé si la source ne fonctionne pas sur ce système.
    var onFailure: (() -> Void)? { get set }
    func start()
    func stop()
    func send(_ command: MediaCommand)
    func seek(to position: TimeInterval)
}
