import AppKit

/// Choix de l'écran qui porte l'île (et la carte d'écran verrouillé, l'arrivée Portal).
enum IslandScreens {
    @MainActor static var current: NSScreen? {
        let primary = NSScreen.screens.first  // écran de la barre de menus
        switch Prefs.screen {
        case .notch:
            // MacBook fermé ou sans encoche : on se rabat sur l'écran principal.
            return NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? primary
        case .main:
            return primary
        case .mouse:
            let p = NSEvent.mouseLocation
            return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? primary
        }
    }
}
