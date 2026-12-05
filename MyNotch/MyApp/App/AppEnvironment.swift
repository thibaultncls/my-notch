import Foundation

/// Conteneur unique des modèles partagés par l'encoche, la barre de menus et les réglages.
final class AppEnvironment {
    static let shared = AppEnvironment()

    let notch = NotchViewModel()
    let media = MediaController()
    let calendar = CalendarService()
    let tray = FileTrayStore()
    let note = NoteStore()

    private init() {
        SettingsKey.registerDefaults()
    }
}

/// Clés des préférences utilisateur (`@AppStorage` / `UserDefaults`).
enum SettingsKey {
    static let haptics = "hapticsEnabled"
    static let openOnHover = "openOnHover"
    static let removeAfterDrag = "removeAfterDrag"
    static let musicLiveActivity = "musicLiveActivity"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            haptics: true,
            openOnHover: true,
            removeAfterDrag: false,
            musicLiveActivity: true,
        ])
    }
}

/// Dossier `~/Library/Application Support/MyNotch`, créé au besoin.
enum AppSupport {
    static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("MyNotch", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
}
