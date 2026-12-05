import AppKit
import Observation
import SwiftUI

enum NotchState {
    case closed
    case open
}

enum NotchTab: String, CaseIterable, Identifiable {
    case home, calendar, tray, note

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Accueil"
        case .calendar: "Agenda"
        case .tray: "Bac"
        case .note: "Note"
        }
    }

    var icon: String {
        switch self {
        case .home: "house.fill"
        case .calendar: "calendar"
        case .tray: "tray.full.fill"
        case .note: "note.text"
        }
    }
}

/// État de l'encoche : ouverte ou fermée, onglet affiché et géométrie de l'écran.
@Observable
final class NotchViewModel {
    /// Courbe utilisée pour toutes les transitions de l'encoche.
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)

    private(set) var state: NotchState = .closed
    var tab: NotchTab = .home
    /// Un fichier est en train d'être glissé au-dessus de l'encoche ouverte.
    var isDropTargeted = false
    /// La note a le focus : l'encoche ne se ferme pas quand le curseur sort.
    var isEditingNote = false

    /// Taille de l'encoche matérielle (ou de la fausse encoche).
    var notchSize = CGSize(width: 185, height: 32)
    var hasPhysicalNotch = true

    /// Taille du corps de l'encoche ouverte (sans les « oreilles » concaves).
    let openSize = CGSize(width: 620, height: 236)

    var isOpen: Bool { state == .open }

    /// Rayons de la forme selon l'état.
    var topRadius: CGFloat { isOpen ? 18 : 6 }
    var bottomRadius: CGFloat { isOpen ? 26 : (hasPhysicalNotch ? 12 : notchSize.height / 2) }

    /// Taille du corps de l'encoche fermée, élargie si de la musique joue.
    func closedSize(showsLiveActivity: Bool) -> CGSize {
        guard showsLiveActivity else { return notchSize }
        let wing = notchSize.height + 14
        return CGSize(width: notchSize.width + wing * 2, height: notchSize.height)
    }

    func open(tab: NotchTab? = nil) {
        withAnimation(Self.spring) {
            if let tab { self.tab = tab }
            if state != .open {
                state = .open
            }
        }
        if UserDefaults.standard.bool(forKey: SettingsKey.haptics) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    func close() {
        guard state != .closed else { return }
        withAnimation(Self.spring) {
            state = .closed
            isDropTargeted = false
            isEditingNote = false
        }
    }

    func select(_ tab: NotchTab) {
        withAnimation(.snappy(duration: 0.28)) {
            self.tab = tab
        }
    }
}
