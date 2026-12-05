import AppKit

/// Lecture en cours via le framework privé MediaRemote.
///
/// Depuis macOS 15.4, seuls les binaires système peuvent l'utiliser. On passe donc par
/// `/usr/bin/perl` et le petit framework `MediaRemoteAdapter` (ungive/mediaremote-adapter,
/// licence BSD-3) livré dans les ressources de l'app. Couvre Spotify, Musique, Deezer,
/// les navigateurs et toute app qui publie ses informations de lecture.
final class MediaRemoteAdapterSource: MediaSource {
    var onUpdate: ((NowPlayingInfo?) -> Void)?
    var onFailure: (() -> Void)?

    private static let perl = URL(fileURLWithPath: "/usr/bin/perl")

    private let scriptPath: String
    private let frameworkPath: String

    private var process: Process?
    private var buffer = Data()
    private var state: [String: Any] = [:]
    private var artwork: NSImage?
    private var artworkID = 0
    private var startedAt = Date()
    private var restartCount = 0
    private var receivedData = false
    private var isStopping = false
    /// Relance différée après un arrêt inattendu (annulée par `stop()`).
    private var restartWorkItem: DispatchWorkItem?

    /// Échoue si les fichiers de l'adaptateur ne sont pas dans l'app.
    init?() {
        guard let resources = Bundle.main.resourceURL,
              let script = Self.find("mediaremote-adapter.pl", in: resources),
              let payload = Self.find("MediaRemoteAdapter.deflate", in: resources),
              let framework = Self.installFramework(from: payload)
        else {
            NSLog("MyNotch: MediaRemoteAdapter introuvable dans les ressources, repli sur AppleScript")
            return nil
        }
        scriptPath = script.path
        frameworkPath = framework.path
    }

    /// Le script Perl attend un dossier `MediaRemoteAdapter.framework` contenant le binaire.
    /// Le binaire est livré compressé (sinon Xcode le lierait à l'app) : on le décompresse
    /// dans Application Support au premier lancement ou quand il change.
    private static func installFramework(from payload: URL) -> URL? {
        let fm = FileManager.default
        let framework = AppSupport.directory.appendingPathComponent("MediaRemoteAdapter.framework", isDirectory: true)
        let binary = framework.appendingPathComponent("MediaRemoteAdapter")
        do {
            let compressed = try Data(contentsOf: payload)
            let data = try (compressed as NSData).decompressed(using: .zlib) as Data
            if let existing = try? Data(contentsOf: binary), existing == data { return framework }
            try fm.createDirectory(at: framework, withIntermediateDirectories: true)
            try data.write(to: binary, options: .atomic)
            return framework
        } catch {
            NSLog("MyNotch: impossible d'installer MediaRemoteAdapter (\(error))")
            return nil
        }
    }

    private static func find(_ name: String, in root: URL) -> URL? {
        let direct = root.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        let nested = root.appendingPathComponent("MediaRemoteAdapter").appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: nested.path) { return nested }
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL {
            if url.lastPathComponent == name { return url }
        }
        return nil
    }

    // MARK: - Flux

    func start() {
        restartWorkItem?.cancel()
        restartWorkItem = nil
        isStopping = false
        startedAt = Date()
        buffer = Data()

        let process = Process()
        process.executableURL = Self.perl
        process.arguments = [scriptPath, frameworkPath, "stream", "--micros", "--debounce=60"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            // Fin de flux (perl s'est arrêté) : on détache le lecteur, sinon il est rappelé en boucle.
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async {
                self?.consume(data)
            }
        }
        process.terminationHandler = { [weak self] proc in
            let status = proc.terminationStatus
            DispatchQueue.main.async {
                self?.processDidExit(proc, status: status)
            }
        }

        do {
            try process.run()
            self.process = process
        } catch {
            NSLog("MyNotch: impossible de lancer l'adaptateur MediaRemote (\(error))")
            output.fileHandleForReading.readabilityHandler = nil
            onFailure?()
        }
    }

    func stop() {
        isStopping = true
        restartWorkItem?.cancel()
        restartWorkItem = nil
        if let process {
            Self.detachOutput(of: process)
            if process.isRunning { process.terminate() }
        }
        process = nil
    }

    private static func detachOutput(of process: Process) {
        (process.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
    }

    private func processDidExit(_ exited: Process, status: Int32) {
        Self.detachOutput(of: exited)
        // Ignore la fin d'un ancien processus (déjà remplacé ou arrêté volontairement).
        guard !isStopping, exited === process else { return }
        process = nil
        // Échec immédiat sans aucune donnée : l'adaptateur ne fonctionne pas sur ce système.
        if !receivedData && Date().timeIntervalSince(startedAt) < 5 {
            NSLog("MyNotch: l'adaptateur MediaRemote s'est arrêté (code \(status)), repli sur AppleScript")
            onFailure?()
            return
        }
        // Arrêt inattendu après avoir fonctionné : on relance quelques fois.
        restartCount += 1
        guard restartCount <= 5 else {
            onFailure?()
            return
        }
        let item = DispatchWorkItem { [weak self] in
            guard let self, !isStopping else { return }
            start()
        }
        restartWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(restartCount), execute: item)
    }

    private func consume(_ data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            handleLine(Data(line))
        }
    }

    private func handleLine(_ line: Data) {
        guard !line.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let payload = object["payload"] as? [String: Any]
        else { return }

        receivedData = true
        restartCount = 0
        let isDiff = object["diff"] as? Bool ?? false

        if isDiff {
            for (key, value) in payload {
                if value is NSNull { state.removeValue(forKey: key) } else { state[key] = value }
            }
        } else {
            state = payload
        }

        if !isDiff || payload.keys.contains("artworkData") {
            updateArtwork()
        }
        onUpdate?(makeInfo())
    }

    private func updateArtwork() {
        guard let base64 = state["artworkData"] as? String,
              let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let image = NSImage(data: data)
        else {
            if state["artworkData"] == nil, artwork != nil {
                artwork = nil
                artworkID += 1
            }
            return
        }
        artwork = image
        artworkID += 1
    }

    private func makeInfo() -> NowPlayingInfo? {
        guard let title = state["title"] as? String, !title.isEmpty else { return nil }

        let micros = { (key: String) -> Double? in
            (self.state[key] as? NSNumber)?.doubleValue
        }
        let duration = (micros("durationMicros") ?? 0) / 1_000_000
        let elapsed = (micros("elapsedTimeMicros") ?? 0) / 1_000_000
        let timestamp = micros("timestampEpochMicros").map { Date(timeIntervalSince1970: $0 / 1_000_000) } ?? Date()

        return NowPlayingInfo(
            title: title,
            artist: state["artist"] as? String ?? "",
            album: state["album"] as? String ?? "",
            artwork: artwork,
            artworkID: artworkID,
            duration: duration,
            elapsed: elapsed,
            timestamp: timestamp,
            isPlaying: state["playing"] as? Bool ?? false,
            bundleID: (state["parentApplicationBundleIdentifier"] as? String) ?? (state["bundleIdentifier"] as? String)
        )
    }

    // MARK: - Commandes

    func send(_ command: MediaCommand) {
        // Identifiants MediaRemote : 2 = lecture/pause, 4 = suivant, 5 = précédent.
        let id = switch command {
        case .togglePlayPause: "2"
        case .next: "4"
        case .previous: "5"
        }
        runOnce(["send", id])
    }

    func seek(to position: TimeInterval) {
        guard position.isFinite else { return }
        runOnce(["seek", String(Int(max(position, 0) * 1_000_000))])
    }

    private func runOnce(_ arguments: [String]) {
        let process = Process()
        process.executableURL = Self.perl
        process.arguments = [scriptPath, frameworkPath] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }
}
