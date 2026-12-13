import PhareCore
import SwiftUI

/// Colonne « Étagère » de l'île : les trois premiers fichiers en vignettes (glisser vers le Finder, clic pour
/// ouvrir), le même contenu que la carte du tiroir en plus serré.
struct ShelfColumn: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        HStack(spacing: FilesColumnSizing.thumbnailSpacing) {
            ForEach(model.shelfItems.prefix(FilesColumnSizing.visibleFiles)) {
                ShelfTile(item: $0, size: FilesColumnSizing.thumbnail, showsName: false)
            }
        }
        .frame(height: FilesColumnSizing.thumbnail, alignment: .leading)
    }
}

/// Colonne « Presse-papiers » de l'île : les trois dernières copies sur une ligne chacune ; un clic recopie.
struct ClipboardColumn: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        VStack(spacing: FilesColumnSizing.clipboardSpacing) {
            ForEach(model.clipboardItems.prefix(FilesColumnSizing.visibleCopies)) { item in
                ClipboardLine(
                    item: item, now: Date(), height: FilesColumnSizing.clipboardRow, showsAge: false, font: 11.5,
                    inset: 0
                ) {
                    model.recopyClipboardItem(item)
                }
            }
        }
    }
}
