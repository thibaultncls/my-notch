import SwiftUI

@main
struct MyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("MyNotch", systemImage: "rectangle.topthird.inset.filled") {
            MenuBarContent()
        }

        Settings {
            SettingsView()
                .environment(AppEnvironment.shared.calendar)
        }
    }
}

private struct MenuBarContent: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Ouvrir l'encoche") {
            AppEnvironment.shared.notch.open()
        }
        Button("Réglages…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quitter MyNotch") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
