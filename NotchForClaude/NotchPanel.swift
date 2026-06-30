import AppKit
import SwiftUI

/// NSPanel flotante, borderless y NO activante: se ve bajo el notch y nunca roba el foco
/// de la terminal. Hospeda el `NotchView` (SwiftUI) y se auto-dimensiona al contenido.
final class NotchPanel: NSPanel {
    init(state: ClaudeState) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 160),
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

        let host = NSHostingView(rootView: NotchView(state: state, topInset: Self.notchHeight, notchWidth: Self.notchWidth, onSizeChange: { [weak self] size in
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

    /// Pantalla con notch (la que tiene safe area arriba); si no hay, la principal.
    private static var notchScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }
    /// Alto del notch (0 en Macs/monitores sin notch).
    static var notchHeight: CGFloat { notchScreen?.safeAreaInsets.top ?? 0 }
    /// Centro y ancho del notch físico, derivados del hueco entre las áreas izquierda y
    /// derecha de la menu bar (no asume que el notch esté centrado en la pantalla).
    /// `nil` si no hay notch (las áreas auxiliares son `nil`).
    private static var notchMetrics: (centerX: CGFloat, width: CGFloat)? {
        guard let screen = notchScreen,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else { return nil }
        let width = max(0, screen.frame.width - left.width - right.width)
        let centerX = screen.frame.minX + left.width + width / 2   // borde izq. del notch + medio ancho
        return (centerX, width)
    }
    /// ponytail: el notch FÍSICO de esta unidad sobra unos pt a la derecha de la región que
    /// reserva macOS (áreas auxiliares). Se ensancha el pill sólo hacia la derecha (izquierda
    /// fija) para taparlo. Único valor a tunear: subir = más a la derecha; bajar = menos.
    static let rightBleed: CGFloat = 6

    /// Centro y ancho del pill colapsado: el ancho real del notch reservado + `rightBleed`,
    /// con el centro corrido medio bleed a la derecha → el borde izquierdo queda igual y sólo
    /// crece hacia la derecha. `nil` si no hay notch.
    private static var pillMetrics: (centerX: CGFloat, width: CGFloat)? {
        guard let m = notchMetrics, m.width > 0 else { return nil }
        return (m.centerX + rightBleed / 2, m.width + rightBleed)
    }
    /// Ancho del pill colapsado (0 si no hay notch).
    static var notchWidth: CGFloat {
        if let w = pillMetrics?.width { return w }
        // áreas auxiliares nil (menu bar oculta / Bartender); el notch sigue ahí.
        return notchHeight > 0 ? 190 : 0
    }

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
        guard size.width > 0, size.height > 0,
              let screen = Self.notchScreen ?? NSScreen.main else { return }
        let full = screen.frame
        // El panel tiene ancho fijo; se centra en el centro REAL del notch (no asume pantalla
        // centrada). La isla crece izq+der por igual dentro del panel.
        let centerX = Self.notchMetrics?.centerX ?? full.midX
        let x = centerX - size.width / 2
        // Con notch: pegado al borde superior, el cuerpo negro se funde con el notch
        // (la vista reserva `topInset` para bajar el contenido bajo el notch).
        // Sin notch: justo bajo la menu bar.
        let y: CGFloat = screen.safeAreaInsets.top > 0
            ? full.maxY - size.height
            : full.maxY - (full.maxY - screen.visibleFrame.maxY) - size.height
        setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }
}
