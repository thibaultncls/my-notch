import AppKit
import Observation
import SwiftUI

/// Crée la fenêtre de l'encoche, la place sur le bon écran et pilote
/// l'ouverture et la fermeture selon la position de la souris.
final class NotchWindowController: NSObject, NSWindowDelegate {
    /// Marge autour de l'encoche ouverte pour laisser la place à l'ombre.
    private static let shadowPadding: CGFloat = 40

    private let env: AppEnvironment
    private var vm: NotchViewModel { env.notch }
    private let panel: NotchPanel
    private let monitor = HoverAndDragMonitor()
    private var keyMonitor: Any?
    private var closeWorkItem: DispatchWorkItem?
    private var screen: NSScreen?
    private var notchCenterX: CGFloat = 0
    /// Le curseur est passé dans l'encoche depuis son ouverture.
    private var hasHoveredSinceOpen = false
    /// Le clic en cours a commencé dans l'encoche ouverte (ex. : glisser un fichier hors du bac).
    private var mouseDownInsideOpenNotch = false
    /// Après une fermeture par Échap, le survol ne rouvre pas tant que le curseur n'est pas sorti.
    private var hoverSuppressedUntilExit = false

    init(environment: AppEnvironment) {
        env = environment
        panel = NotchPanel(contentRect: .zero)
        super.init()

        let root = NotchRootView()
            .environment(env.notch)
            .environment(env.media)
            .environment(env.calendar)
            .environment(env.tray)
            .environment(env.note)
        let hosting = NotchHostingView(rootView: root)
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.delegate = self
        panel.ignoresMouseEvents = true

        layoutForCurrentScreen()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        monitor.handler = { [weak self] event in self?.handle(event) }
        monitor.start()

        // Échap ferme l'encoche.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 53, vm.isOpen else { return event }
            hoverSuppressedUntilExit = true
            vm.close()
            return nil
        }

        observeState()
    }

    // MARK: - Géométrie

    @objc private func screensDidChange() {
        layoutForCurrentScreen()
    }

    /// Écran avec encoche en priorité, sinon l'écran principal.
    private func pickScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func layoutForCurrentScreen() {
        guard let screen = pickScreen() else { return }
        self.screen = screen
        let frame = screen.frame

        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let width = right.minX - left.maxX
            vm.notchSize = CGSize(width: width, height: screen.safeAreaInsets.top)
            vm.hasPhysicalNotch = true
            notchCenterX = left.maxX + width / 2
        } else {
            // Pas d'encoche : fausse encoche en pilule, de la hauteur de la barre de menus.
            let menuBarHeight = max(frame.maxY - screen.visibleFrame.maxY, 24)
            vm.notchSize = CGSize(width: 190, height: menuBarHeight)
            vm.hasPhysicalNotch = false
            notchCenterX = frame.midX
        }

        let width = vm.openSize.width + 2 * 18 + 2 * Self.shadowPadding
        let height = vm.openSize.height + Self.shadowPadding
        let rect = NSRect(x: notchCenterX - width / 2, y: frame.maxY - height, width: width, height: height)
        panel.setFrame(rect, display: true)
    }

    /// Zone de déclenchement autour de l'encoche fermée (coordonnées écran).
    private var closedHotRect: NSRect {
        guard let screen else { return .zero }
        let size = vm.closedSize(showsLiveActivity: env.media.showsLiveActivity)
        let width = size.width + 2 * 6 + 16
        let height = size.height + 6
        return NSRect(x: notchCenterX - width / 2, y: screen.frame.maxY - height, width: width, height: height)
    }

    /// Zone plus large utilisée pendant un glisser de fichier.
    private var dragHotRect: NSRect {
        closedHotRect.insetBy(dx: -70, dy: -40)
    }

    /// Zone de l'encoche ouverte (avec une petite tolérance).
    private var openRect: NSRect {
        guard let screen else { return .zero }
        let width = vm.openSize.width + 2 * 18
        let height = vm.openSize.height
        return NSRect(x: notchCenterX - width / 2, y: screen.frame.maxY - height, width: width, height: height)
            .insetBy(dx: -8, dy: -8)
    }

    // MARK: - Souris

    private func handle(_ event: HoverAndDragMonitor.Event) {
        switch event {
        case let .moved(point, isDraggingContent):
            if vm.isOpen {
                if openRect.contains(point) {
                    hasHoveredSinceOpen = true
                    cancelScheduledClose()
                } else if isDraggingContent {
                    // Un fichier sorti du bac : on garde l'encoche jusqu'au lâcher.
                    if !mouseDownInsideOpenNotch { scheduleClose() }
                } else if hasHoveredSinceOpen && !vm.isEditingNote {
                    scheduleClose()
                }
            } else if isDraggingContent {
                if dragHotRect.contains(point) {
                    openNotch(tab: .tray)
                }
            } else if hoverSuppressedUntilExit {
                if !closedHotRect.contains(point) { hoverSuppressedUntilExit = false }
            } else if UserDefaults.standard.bool(forKey: SettingsKey.openOnHover), closedHotRect.contains(point) {
                openNotch(tab: nil)
            }

        case let .mouseDown(point):
            mouseDownInsideOpenNotch = vm.isOpen && openRect.contains(point)
            if vm.isOpen {
                if !openRect.contains(point) { vm.close() }
            } else if closedHotRect.contains(point) {
                openNotch(tab: nil)
            }

        case let .mouseUp(point):
            if mouseDownInsideOpenNotch, vm.isOpen, !openRect.contains(point), !vm.isEditingNote {
                scheduleClose()
            }
            mouseDownInsideOpenNotch = false
        }
    }

    private func openNotch(tab: NotchTab?) {
        hoverSuppressedUntilExit = false
        cancelScheduledClose()
        hasHoveredSinceOpen = true
        vm.open(tab: tab)
    }

    private func scheduleClose() {
        guard closeWorkItem == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            closeWorkItem = nil
            // La note a pu prendre le focus pendant le délai.
            if !openRect.contains(NSEvent.mouseLocation), !vm.isEditingNote { vm.close() }
        }
        closeWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }

    private func cancelScheduledClose() {
        closeWorkItem?.cancel()
        closeWorkItem = nil
    }

    // MARK: - Suivi de l'état

    /// Synchronise la fenêtre avec l'état du modèle (clics traversants quand fermée).
    private func observeState() {
        withObservationTracking {
            _ = vm.state
        } onChange: { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                applyState()
                observeState()
            }
        }
    }

    private func applyState() {
        if vm.isOpen {
            panel.ignoresMouseEvents = false
            // Ouverture depuis le menu : le curseur n'est pas encore dans l'encoche.
            if !openRect.contains(NSEvent.mouseLocation) { hasHoveredSinceOpen = false }
        } else {
            panel.ignoresMouseEvents = true
            hasHoveredSinceOpen = false
            cancelScheduledClose()
            if panel.isKeyWindow { panel.resignKey() }
        }
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        guard vm.isEditingNote else { return }
        vm.isEditingNote = false
        if !openRect.contains(NSEvent.mouseLocation) { vm.close() }
    }
}
