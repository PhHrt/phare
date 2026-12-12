import SwiftUI
import UniformTypeIdentifiers

/// Glisser-déposer pour réordonner : on glisse un élément (son identifiant en texte) et on le dépose sur un autre.
/// Même mécanique que l'éditeur du Général ; `onMove` reçoit l'identifiant glissé.
struct ItemReorderDrop: DropDelegate {
    let onMove: @MainActor (String) -> Void

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let onMove = onMove
        _ = provider.loadObject(ofClass: NSString.self) { @Sendable object, _ in
            guard let raw = object as? String else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { onMove(raw) } }
        }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
}

extension View {
    /// L'élément se glisse (identifiant `id`) et reçoit les autres : `onMove` dit lequel vient se placer avant lui.
    func reorderable(id: String, onMove: @escaping @MainActor (String) -> Void) -> some View {
        onDrag { NSItemProvider(object: id as NSString) }
            .onDrop(of: [.plainText], delegate: ItemReorderDrop(onMove: onMove))
    }
}
