import AppKit
import SwiftUI

/// NSPanel flotante, borderless y NO activante: se ve bajo el notch y nunca roba el foco
/// de la terminal. Hospeda el `NotchView` (SwiftUI) y se auto-dimensiona al contenido.
final class NotchPanel: NSPanel {
    init(state: ClaudeState) {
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

        let host = NSHostingView(rootView: NotchView(state: state, onSizeChange: { [weak self] size in
            self?.fit(to: size)
        }))
        host.autoresizingMask = [.width, .height]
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
        fit(to: frame.size)
        orderFrontRegardless()
    }

    /// Reposiciona conservando el tamaño actual (cambio de pantallas/notch).
    @objc func reposition() {
        fit(to: frame.size)
    }

    /// Redimensiona el panel al contenido SwiftUI y lo re-centra bajo el notch.
    /// La animación vive en el spring de SwiftUI; la ventana sólo sigue el tamaño
    /// reportado en cada tick (instantáneo), así no compiten dos animaciones.
    func fit(to size: CGSize) {
        guard size.width > 0, size.height > 0, let screen = NSScreen.main else { return }
        let full = screen.frame
        // Con notch, `safeAreaInsets.top` ≈ alto del notch; sin notch caemos al hueco
        // entre frame y visibleFrame (la menu bar).
        let topInset = screen.safeAreaInsets.top > 0
            ? screen.safeAreaInsets.top
            : (full.maxY - screen.visibleFrame.maxY)
        let x = full.midX - size.width / 2
        let y = full.maxY - topInset - size.height
        setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }
}
