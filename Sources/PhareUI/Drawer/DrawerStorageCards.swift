import PhareCore
import SwiftUI

/// Carte « Étagère » de l'Aperçu : jusqu'à trois vignettes (on peut les glisser vers le Finder comme ailleurs)
/// et le bouton AirDrop. Vide, elle invite à déposer des fichiers sur l'encoche.
struct ShelfOverviewCard: View {
    @Environment(IslandModel.self) private var island

    var body: some View {
        DrawerCardFrame(label: "Étagère") {
            if island.shelfItems.isEmpty {
                Text("Dépose des fichiers sur l'encoche")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .frame(height: DrawerSizing.emptyRow, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(island.shelfItems.prefix(DrawerSizing.shelfVisibleFiles)) { ShelfTile(item: $0, size: 44) }
                    Spacer(minLength: 4)
                    Button {
                        island.airDropShelf()
                    } label: {
                        Image(systemName: "dot.radiowaves.up.forward")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .help("Envoyer en AirDrop")
                }
                .frame(height: DrawerSizing.shelfThumbnailRow, alignment: .top)
            }
        }
    }
}

/// Carte « Presse-papiers » de l'Aperçu : les trois dernières copies, une ligne chacune, l'heure à droite ; un clic
/// recopie. Mêmes éléments que l'historique (jamais de mot de passe : le fournisseur les écarte déjà).
struct ClipboardOverviewCard: View {
    @Environment(IslandModel.self) private var island
    let now: Date

    var body: some View {
        DrawerCardFrame(label: "Presse-papiers") {
            if island.clipboardItems.isEmpty {
                Text("Rien de copié depuis le lancement de \(PhareHost.appName).")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(height: DrawerSizing.emptyRow, alignment: .leading)
            } else {
                VStack(spacing: DrawerSizing.clipboardSpacing) {
                    ForEach(island.clipboardItems.prefix(DrawerSizing.clipboardVisibleRows)) { item in
                        ClipboardLine(item: item, now: now, height: DrawerSizing.clipboardRow, showsAge: true) {
                            island.recopyClipboardItem(item)
                        }
                    }
                }
            }
        }
    }
}

/// Une ligne de copie : aperçu tronqué, heure relative en tertiaire (si la place le permet) ; un clic recopie.
struct ClipboardLine: View {
    let item: ClipboardHistory.Item
    let now: Date
    let height: CGFloat
    var showsAge = true
    var font: CGFloat = 12
    var inset: CGFloat = 6
    let pick: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 6) {
                Text(item.preview).font(.system(size: font)).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                if showsAge {
                    Text(ClipboardHistory.ageLabel(item.copiedAt, now: now))
                        .font(.system(size: 10.5)).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
                }
            }
            .padding(.horizontal, inset)
            .frame(height: height)
            .background(
                .white.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Clic : recopier")
    }
}
