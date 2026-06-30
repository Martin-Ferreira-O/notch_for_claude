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

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    // Un panel borderless por defecto no puede ser key; lo permitimos sólo si hace falta.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show() {
        reposition()
        orderFrontRegardless()
    }

    /// Centra horizontalmente y pega el borde superior del panel justo bajo el notch
    /// (o bajo la menu bar si la pantalla no tiene notch).
    @objc func reposition() {
        guard let screen = NSScreen.main else { return }
        let full = screen.frame
        // Con notch, `safeAreaInsets.top` ≈ alto de la menubar/notch; sin notch es 0,
        // así que caemos al hueco entre frame y visibleFrame (la menu bar).
        let topInset = screen.safeAreaInsets.top > 0
            ? screen.safeAreaInsets.top
            : (full.maxY - screen.visibleFrame.maxY)
        let size = frame.size
        let x = full.midX - size.width / 2
        let y = full.maxY - topInset - size.height
        setFrameOrigin(NSPoint(x: x, y: y))
    }
}
