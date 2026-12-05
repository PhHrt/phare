import AppKit
import SwiftUI

/// Fenêtre du tiroir : transparente, non activante, sans clavier ; sur tous les espaces.
final class DrawerPanel: NSPanel {
    init() {
        // Créée tout de suite à sa taille (une fenêtre de taille nulle met la mise en page de SwiftUI en boucle).
        super.init(contentRect: NSRect(x: 0, y: 0, width: 360, height: 800), styleMask: [.borderless, .nonactivatingPanel],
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

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Le cadre déborde de l'écran pendant que le tiroir est hors champ : macOS ne doit pas le ramener.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
