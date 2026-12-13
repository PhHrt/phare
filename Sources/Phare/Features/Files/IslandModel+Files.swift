import AppKit
import PhareCore
import SwiftUI

extension IslandModel {
    var shelfVisible: Bool { Prefs.shelf && (!shelfItems.isEmpty || shelfTargeted) }
}

extension IslandModel {
    /// Recopie un élément de l'historique (clic sur une ligne d'une carte, d'une colonne ou de la Bibliothèque) :
    /// même geste partout, avec le retour haptique et le toast « Copié ».
    func recopyClipboardItem(_ item: ClipboardHistory.Item) {
        copyClipboardItem(item)
        if Prefs.haptics { Haptics.tap() }
        post(Toast(kind: .copied))
    }
}
