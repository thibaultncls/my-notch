import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let env = AppEnvironment.shared
        env.media.start()
        env.calendar.start()
        notchController = NotchWindowController(environment: env)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppEnvironment.shared.media.stop()
        AppEnvironment.shared.note.saveNow()
    }
}
