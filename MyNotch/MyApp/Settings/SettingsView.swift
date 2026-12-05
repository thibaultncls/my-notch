import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(CalendarService.self) private var calendar
    @AppStorage(SettingsKey.openOnHover) private var openOnHover = true
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.musicLiveActivity) private var musicLiveActivity = true
    @AppStorage(SettingsKey.removeAfterDrag) private var removeAfterDrag = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Général") {
                Toggle("Lancer MyNotch à l'ouverture de session", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Toggle("Ouvrir l'encoche au survol (sinon au clic)", isOn: $openOnHover)
                Toggle("Retour haptique à l'ouverture", isOn: $haptics)
            }

            Section("Musique") {
                Toggle("Afficher la lecture en cours dans l'encoche fermée", isOn: $musicLiveActivity)
                LabeledContent("Source", value: AppEnvironment.shared.media.sourceName)
            }

            Section("Bac à fichiers") {
                Toggle("Retirer un fichier du bac après l'avoir glissé ailleurs", isOn: $removeAfterDrag)
            }

            Section("Autorisations") {
                LabeledContent("Calendrier", value: label(for: calendar.eventsAccess))
                LabeledContent("Rappels", value: label(for: calendar.remindersAccess))
                Button("Demander l'accès") { calendar.requestAccessIfNeeded() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(for access: CalendarService.Access) -> String {
        switch access {
        case .granted: "Autorisé"
        case .denied: "Refusé"
        case .unknown: "Non demandé"
        }
    }
}
