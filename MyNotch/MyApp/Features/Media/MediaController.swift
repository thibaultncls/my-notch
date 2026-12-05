import AppKit
import CoreImage
import Observation
import SwiftUI

/// Lecture en cours, toutes apps confondues (Spotify, Musique, Deezer, navigateurs…).
@Observable
final class MediaController {
    private(set) var info: NowPlayingInfo?
    private(set) var accentColor: Color = .white
    private(set) var sourceName = ""

    private var source: MediaSource?
    private var lastAccentArtworkID = -1
    @ObservationIgnored private var hideWorkItem: DispatchWorkItem?
    /// Reste vrai quelques secondes après une pause, pour éviter que l'encoche « saute ».
    private(set) var recentlyPlaying = false

    var isPlaying: Bool { info?.isPlaying ?? false }

    /// L'encoche fermée affiche l'activité musicale.
    var showsLiveActivity: Bool {
        guard info != nil, UserDefaults.standard.bool(forKey: SettingsKey.musicLiveActivity) else { return false }
        return isPlaying || recentlyPlaying
    }

    func start() {
        if let adapter = MediaRemoteAdapterSource() {
            use(adapter)
        } else {
            fallBackToAppleScript()
        }
    }

    func stop() {
        source?.stop()
    }

    private func fallBackToAppleScript() {
        guard !(source is AppleScriptSource) else { return }
        source?.stop()
        use(AppleScriptSource())
    }

    private func use(_ newSource: MediaSource) {
        source = newSource
        sourceName = newSource is AppleScriptSource ? "AppleScript" : "MediaRemote"
        newSource.onUpdate = { [weak self] info in
            self?.apply(info)
        }
        // Branché avant start() : un échec immédiat au lancement doit déclencher le repli.
        if !(newSource is AppleScriptSource) {
            newSource.onFailure = { [weak self] in
                self?.fallBackToAppleScript()
            }
        }
        newSource.start()
    }

    private func apply(_ newInfo: NowPlayingInfo?) {
        let wasPlaying = isPlaying
        withAnimation(.smooth(duration: 0.35)) {
            info = newInfo
        }

        if let newInfo, newInfo.artworkID != lastAccentArtworkID {
            lastAccentArtworkID = newInfo.artworkID
            var color = Color.white
            if let artwork = newInfo.artwork, let average = Self.averageColor(of: artwork) { color = average }
            withAnimation(.easeInOut(duration: 0.5)) { accentColor = color }
        }

        // Garde l'activité visible 4 s après une pause.
        if wasPlaying && !isPlaying {
            recentlyPlaying = true
            hideWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                withAnimation(NotchViewModel.spring) { self?.recentlyPlaying = false }
            }
            hideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: item)
        } else if isPlaying {
            hideWorkItem?.cancel()
            recentlyPlaying = false
        }
    }

    // MARK: - Commandes

    func togglePlayPause() {
        // Mise à jour immédiate de l'interface, confirmée ensuite par la source.
        if var current = info {
            current.elapsed = current.elapsed(at: .now)
            current.timestamp = .now
            current.isPlaying.toggle()
            info = current
        }
        source?.send(.togglePlayPause)
    }

    func next() { source?.send(.next) }
    func previous() { source?.send(.previous) }

    func seek(to position: TimeInterval) {
        guard position.isFinite else { return }
        if var current = info {
            current.elapsed = position
            current.timestamp = .now
            info = current
        }
        source?.seek(to: position)
    }

    /// Ouvre l'app qui joue (Spotify, Musique, Deezer…).
    func openSourceApp() {
        guard let bundleID = info?.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    var sourceAppIcon: NSImage? {
        guard let bundleID = info?.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    // MARK: - Couleur de la pochette

    private static let ciContext = CIContext(options: [.workingColorSpace: NSNull()])

    /// Couleur moyenne de la pochette, éclaircie pour rester lisible sur fond noir.
    private static func averageColor(of image: NSImage) -> Color? {
        guard let tiff = image.tiffRepresentation, let input = CIImage(data: tiff) else { return nil }
        let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: input,
            kCIInputExtentKey: CIVector(cgRect: input.extent),
        ])
        guard let output = filter?.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            output,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        let color = NSColor(
            red: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: 1
        )
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.usingColorSpace(.deviceRGB)?.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(s * 1.1, 0.85), brightness: max(b, 0.75))
    }
}
