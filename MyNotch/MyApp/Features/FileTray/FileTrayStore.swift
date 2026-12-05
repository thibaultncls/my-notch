import AppKit
import Observation
import QuickLookThumbnailing
import SwiftUI

/// Un fichier posé dans le bac (on garde un signet, pas une copie).
struct TrayItem: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var bookmark: Data
    var addedAt: Date

    /// Résout le signet (suit les fichiers déplacés ou renommés).
    func resolveURL() -> URL? {
        var stale = false
        return try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI], bookmarkDataIsStale: &stale)
    }
}

/// Étagère temporaire : les fichiers restent jusqu'à ce qu'on les retire.
@Observable
final class FileTrayStore {
    private(set) var items: [TrayItem] = []
    /// Vignettes Quick Look, chargées à la demande.
    private(set) var thumbnails: [UUID: NSImage] = [:]

    @ObservationIgnored private let fileURL = AppSupport.directory.appendingPathComponent("tray.json")

    init() {
        load()
    }

    // MARK: - Ajout / retrait

    func add(_ urls: [URL]) {
        var added: [TrayItem] = []
        for url in urls {
            let existing = items.contains { $0.resolveURL()?.standardizedFileURL == url.standardizedFileURL }
            guard !existing,
                  let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            else { continue }
            added.append(TrayItem(id: UUID(), name: url.lastPathComponent, bookmark: bookmark, addedAt: .now))
        }
        guard !added.isEmpty else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            items.append(contentsOf: added)
        }
        save()
    }

    func remove(_ item: TrayItem) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            items.removeAll { $0.id == item.id }
        }
        thumbnails[item.id] = nil
        save()
    }

    func removeAll() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            items.removeAll()
        }
        thumbnails.removeAll()
        save()
    }

    // MARK: - Actions

    func open(_ item: TrayItem) {
        guard let url = item.resolveURL() else { return }
        NSWorkspace.shared.open(url)
    }

    func revealInFinder(_ item: TrayItem) {
        guard let url = item.resolveURL() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func airDrop(_ items: [TrayItem]) {
        let urls = items.compactMap { $0.resolveURL() }
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        NSApp.activate()
        service.perform(withItems: urls)
    }

    func copyToPasteboard(_ items: [TrayItem]) {
        let urls = items.compactMap { $0.resolveURL() } as [NSURL]
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(urls)
    }

    // MARK: - Vignettes

    func loadThumbnail(for item: TrayItem, size: CGSize) {
        guard thumbnails[item.id] == nil, let url = item.resolveURL() else { return }
        // Icône Finder en attendant la vignette.
        thumbnails[item.id] = NSWorkspace.shared.icon(forFile: url.path)

        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: scale, representationTypes: .thumbnail)
        let id = item.id
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let image = representation?.nsImage else { return }
            DispatchQueue.main.async {
                guard self?.items.contains(where: { $0.id == id }) == true else { return }
                withAnimation(.easeOut(duration: 0.2)) { self?.thumbnails[id] = image }
            }
        }
    }

    // MARK: - Persistance

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([TrayItem].self, from: data)
        else { return }
        // On retire les fichiers qui n'existent plus et on rafraîchit les noms.
        items = decoded.compactMap { item in
            guard let url = item.resolveURL(), FileManager.default.fileExists(atPath: url.path) else { return nil }
            var updated = item
            updated.name = url.lastPathComponent
            return updated
        }
        if items.count != decoded.count { save() }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
