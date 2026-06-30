import AppKit
import SwiftUI

/// NSPanel flotante, borderless y NO activante: se ve bajo el notch y nunca roba el foco
/// de la terminal. Hospeda el `NotchView` (SwiftUI) y se auto-dimensiona al contenido.
final class NotchPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .statusBar
        becomesKeyOnlyIfNeeded = true        // requisito duro: no robar foco
        hidesOnDeactivate = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovable = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let host = NSHostingView(rootView: NotchView())
        host.sizingOptions = [.preferredContentSize]
        contentView = host
    }

    // Un panel borderless por defecto no puede ser key; lo permitimos sólo si hace falta.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show() {
        orderFrontRegardless()
    }
}
