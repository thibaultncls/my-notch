import Foundation
import Observation

/// Note rapide, enregistrée automatiquement dans Application Support.
@Observable
final class NoteStore {
    var text: String = "" {
        didSet { scheduleSave() }
    }

    @ObservationIgnored private let fileURL = AppSupport.directory.appendingPathComponent("note.txt")
    @ObservationIgnored private var saveWorkItem: DispatchWorkItem?
    @ObservationIgnored private var isLoading = false

    init() {
        isLoading = true
        text = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        isLoading = false
    }

    private func scheduleSave() {
        guard !isLoading else { return }
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    func saveNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
