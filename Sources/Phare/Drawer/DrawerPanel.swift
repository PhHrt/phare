import AppKit
import SwiftUI

/// Fenêtre du tiroir : transparente, non activante ; sur tous les espaces. Elle ne prend le clavier que pendant
/// une recherche dans la Bibliothèque (comme l'île pendant une saisie).
final class DrawerPanel: NSPanel {
    init() {
        // Créée tout de suite à sa taille (une fenêtre de taille nulle met la mise en page de SwiftUI en boucle).
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 800), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        isFloatingPanel = true
        // Juste sous l'île (barre des menus + 3) : l'île reste toujours au-dessus.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        // Sombre comme l'île, quel que soit le thème de macOS.
        appearance = NSAppearance(named: .darkAqua)
    }

    /// Vrai seulement pendant que le champ de recherche sert ; le reste du temps, le tiroir ne prend jamais le clavier.
    var acceptsKeyboard = false
    override var canBecomeKey: Bool { acceptsKeyboard }
    override var canBecomeMain: Bool { false }

    /// Le cadre déborde de l'écran pendant que le tiroir est hors champ : macOS ne doit pas le ramener.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Hôte du tiroir : même réglages que celui de l'île (taille imposée par la fenêtre, premier clic accepté), et les
/// clics hors du verre (la fenêtre fait toute la hauteur) ne l'atteignent pas : `hitTest` répond « rien ».
final class DrawerHostingView<Content: View>: NSHostingView<Content> {
    /// Cadre du verre en coordonnées d'écran.
    var glassRect: () -> NSRect = { .zero }

    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let window else { return super.hitTest(point) }
        let onScreen = window.convertPoint(toScreen: convert(convert(point, from: superview), to: nil))
        return glassRect().contains(onScreen) ? super.hitTest(point) : nil
    }
}
