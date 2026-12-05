import AppKit
import SwiftUI

/// Source de glisser AppKit pour un élément du bac.
///
/// `onDrag` de SwiftUI ne dit pas si le dépôt a réussi. `NSDraggingSource` le dit
/// (`draggingSession(_:endedAt:operation:)`), ce qui permet de ne retirer l'élément du bac
/// que s'il a vraiment été déposé. La vue gère aussi le double-clic, le clic droit et le survol.
struct TrayDragSource: NSViewRepresentable {
    struct MenuEntry {
        let title: String
        let action: (() -> Void)?

        init(title: String, action: @escaping () -> Void) {
            self.title = title
            self.action = action
        }

        private init() {
            title = ""
            action = nil
        }

        static let separator = MenuEntry()
    }

    let url: URL?
    let image: NSImage?
    let onOpen: () -> Void
    let onHover: (Bool) -> Void
    let onDragEnded: (_ dropped: Bool) -> Void
    let menuItems: [MenuEntry]

    func makeNSView(context: Context) -> DragSourceView {
        let view = DragSourceView()
        update(view)
        return view
    }

    func updateNSView(_ view: DragSourceView, context: Context) {
        update(view)
    }

    private func update(_ view: DragSourceView) {
        view.url = url
        view.image = image
        view.onOpen = onOpen
        view.onHover = onHover
        view.onDragEnded = onDragEnded
        view.menuItems = menuItems
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var url: URL?
    var image: NSImage?
    var onOpen: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }
    var onDragEnded: (Bool) -> Void = { _ in }
    var menuItems: [TrayDragSource.MenuEntry] = []

    private var mouseDownEvent: NSEvent?
    private var trackingArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Survol

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }

    // MARK: - Clics et glisser

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        if event.clickCount == 2 { onOpen() }
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = mouseDownEvent, let url else { return }
        let dx = event.locationInWindow.x - down.locationInWindow.x
        let dy = event.locationInWindow.y - down.locationInWindow.y
        guard hypot(dx, dy) > 3 else { return }
        mouseDownEvent = nil

        let draggingItem = NSDraggingItem(pasteboardWriter: url as NSURL)
        let preview = image ?? NSWorkspace.shared.icon(forFile: url.path)
        let side: CGFloat = 64
        let frame = NSRect(
            x: down.locationInWindow.x - side / 2,
            y: down.locationInWindow.y - side / 2,
            width: side,
            height: side
        )
        draggingItem.setDraggingFrame(convert(frame, from: nil), contents: preview)
        beginDraggingSession(with: [draggingItem], event: down, source: self)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        for entry in menuItems {
            guard let action = entry.action else {
                menu.addItem(.separator())
                continue
            }
            menu.addItem(ClosureMenuItem(title: entry.title, action: action))
        }
        return menu
    }

    // MARK: - NSDraggingSource

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Copie : le Finder ne déplace pas le fichier d'origine.
        context == .outsideApplication ? [.copy, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragEnded(operation != [])
    }
}

/// Élément de menu qui exécute une closure.
private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, action handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) n'est pas disponible")
    }

    @objc private func run() {
        handler()
    }
}
