import PhareCore
import SwiftUI

/// Ouvre les réglages et les amène devant les autres fenêtres. Phare n'a pas d'icône dans le Dock : sans cela,
/// la fenêtre s'ouvre souvent derrière l'app au premier plan.
enum SettingsWindow {
    @MainActor static func show(_ open: OpenSettingsAction) {
        NSApp.activate(ignoringOtherApps: true)
        open()
        // La fenêtre est créée au tour suivant : on la cherche alors pour la mettre au premier plan.
        DispatchQueue.main.async {
            guard
                let window = NSApp.windows.first(where: {
                    $0.identifier?.rawValue.contains("Settings") == true || $0.title.contains("Réglages")
                        || $0.title.contains("Settings")
                })
            else { return }
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
