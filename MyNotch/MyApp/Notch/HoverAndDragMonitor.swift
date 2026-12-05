import AppKit

/// Surveille la souris dans tout le système (sans permission Accessibilité) :
/// déplacements, clics et glisser-déposer de fichiers.
final class HoverAndDragMonitor {
    enum Event {
        /// Le curseur a bougé (`isDraggingContent` : un glisser-déposer avec contenu est en cours).
        case moved(NSPoint, isDraggingContent: Bool)
        case mouseDown(NSPoint)
        case mouseUp(NSPoint)
    }

    var handler: ((Event) -> Void)?

    private var monitors: [Any] = []
    private var dragChangeCountAtMouseDown = NSPasteboard(name: .drag).changeCount
    private var isMouseDown = false

    func start() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]

        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.process(event)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.process(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func process(_ event: NSEvent) {
        let location = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown:
            isMouseDown = true
            dragChangeCountAtMouseDown = NSPasteboard(name: .drag).changeCount
            handler?(.mouseDown(location))
        case .leftMouseUp:
            isMouseDown = false
            handler?(.mouseUp(location))
        case .leftMouseDragged:
            // Le presse-papiers de glisser change quand un vrai contenu (fichier…) est glissé.
            let dragging = isMouseDown && NSPasteboard(name: .drag).changeCount != dragChangeCountAtMouseDown
            handler?(.moved(location, isDraggingContent: dragging))
        default:
            handler?(.moved(location, isDraggingContent: false))
        }
    }

    deinit {
        monitors.forEach(NSEvent.removeMonitor)
    }
}
