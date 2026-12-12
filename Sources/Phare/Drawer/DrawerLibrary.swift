import AppKit
import PhareCore
import SwiftUI

/// Troisième page du tiroir, « Bibliothèque » : une recherche, puis l'étagère (fichiers déposés sur l'île) et
/// l'historique du presse-papiers, chacun seulement si sa fonction est dans le tiroir et activée. La recherche filtre les deux en direct ; la page défile si elle déborde.
/// Les fichiers glissés sur la page vont sur l'étagère.
struct DrawerLibraryView: View {
    @Environment(DrawerModel.self) private var drawer
    @Environment(IslandModel.self) private var island
    @State private var dropTargeted = false

    private var query: String { drawer.query.trimmingCharacters(in: .whitespaces) }
    private var files: [ShelfItem] { Shelf(items: island.shelfItems).search(drawer.query) }
    private var clips: [ClipboardHistory.Item] { ClipboardHistory(items: island.clipboardItems).search(drawer.query) }
    /// Dernier fichier reçu de l'iPhone, s'il correspond à la recherche.
    private var received: PortalItem? {
        guard island.portalRecent, let item = PortalService.shared.recent else { return nil }
        return query.isEmpty || item.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            ? item : nil
    }

    var body: some View {
        VStack(spacing: DrawerLayout.spacing) {
            DrawerSearchField()
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: DrawerLayout.spacing) {
                    if island.isShownInDrawer(.shelf) { shelfSection }
                    if let received { receivedSection(received) }
                    if island.isShownInDrawer(.clipboard) { clipboardSection }
                }
                // Hauteur naturelle du contenu : le tiroir s'y ajuste (recherche et espacement en plus).
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { height in
                    let total = 30 + DrawerLayout.spacing + height
                    if abs(drawer.libraryContentHeight - total) > 0.5 { drawer.libraryContentHeight = total }
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            // L'étagère n'est pas ici (île) ou est masquée : le dépôt n'a pas lieu sur cette page.
            island.isShownInDrawer(.shelf) && island.acceptShelfDrop(providers)
        }
        .animation(.easeOut(duration: 0.15), value: dropTargeted)
    }

    // MARK: Étagère

    private var shelfTitle: String {
        switch island.shelfItems.count {
        case 0: String(localized: "Étagère")
        case 1: String(localized: "Étagère · 1 fichier")
        case let n: String(localized: "Étagère · \(n) fichiers")
        }
    }

    private var shelfSection: some View {
        DrawerCardFrame(label: LocalizedStringKey(shelfTitle)) {
            VStack(alignment: .leading, spacing: 8) {
                if island.shelfItems.isEmpty {
                    emptyState(symbol: "tray.and.arrow.down", text: "Dépose tes fichiers ici", tint: .cyan)
                } else if files.isEmpty {
                    emptyState(symbol: "magnifyingglass", text: "Aucun fichier ne correspond.")
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 2)], alignment: .leading, spacing: 6)
                    {
                        ForEach(files) { ShelfTile(item: $0, size: 44, showsRemove: true) }
                    }
                }
                if !island.shelfItems.isEmpty { shelfActions }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .foregroundStyle(.cyan.opacity(dropTargeted ? 0.9 : 0))
        )
    }

    private var shelfActions: some View {
        HStack(spacing: 6) {
            action("AirDrop", "dot.radiowaves.up.forward") { island.airDropShelf() }
                .help("Envoyer en AirDrop")
            if Prefs.portal {
                action("iPhone", "iphone.and.arrow.forward") { island.sendShelfToPhone() }
                    .help("Envoyer à l'iPhone avec Portal (récupéré à l'ouverture de l'app)")
            }
            action(String(localized: "Vider"), "xmark") { island.clearShelf() }
                .help("Vider l'étagère (les fichiers ne sont pas supprimés)")
        }
    }

    private func action(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label {
                Text(title).foregroundStyle(.primary)
            } icon: {
                Image(systemName: symbol)
            }
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.small)
    }

    // MARK: Reçu de l'iPhone

    private func receivedSection(_ item: PortalItem) -> some View {
        DrawerCardFrame(label: "Reçu de l'iPhone") {
            PortalReceivedTile(item: item)
        }
    }

    // MARK: Presse-papiers

    private var clipboardSection: some View {
        DrawerCardFrame(label: "Presse-papiers") {
            VStack(spacing: 2) {
                if island.clipboardItems.isEmpty {
                    emptyState(symbol: "doc.on.clipboard", text: "Rien de copié depuis le lancement de Phare.")
                } else if clips.isEmpty {
                    emptyState(symbol: "magnifyingglass", text: "Aucun résultat.")
                } else {
                    ForEach(clips) { item in
                        ClipboardRow(item: item, selected: false) { copy(item) }
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if !island.clipboardItems.isEmpty {
                Button("Tout effacer") { island.clearClipboardHistory() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(12)
            }
        }
    }

    private func copy(_ item: ClipboardHistory.Item) {
        island.copyClipboardItem(item)
        if Prefs.haptics { Haptics.tap() }
        island.post(Toast(kind: .copied))
    }

    private func emptyState(symbol: String, text: LocalizedStringKey, tint: Color = .secondary) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(tint)
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }
}

/// Champ de recherche de la Bibliothèque. La fenêtre du tiroir ne prend jamais le clavier d'elle-même : tant que
/// la recherche n'est pas commencée, une couche transparente reçoit le clic ; elle demande le clavier au tiroir
/// (`searching`), puis le champ prend le focus dès que la fenêtre est devenue la fenêtre clavier.
struct DrawerSearchField: View {
    @Environment(DrawerModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).frame(width: 16)
            TextField("Rechercher", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .focused($focused)
                .onExitCommand { model.requestClose() }
            if !model.query.isEmpty {
                Button {
                    model.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Effacer la recherche")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            if !model.searching {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.searching = true }
            }
        }
        .onChange(of: model.keyboardActive) { _, active in
            if active { focused = true }
        }
        // Le champ a perdu le focus (clic ailleurs dans le tiroir) : le clavier est rendu.
        .onChange(of: focused) { _, isFocused in
            if !isFocused { model.searching = false }
        }
    }
}
