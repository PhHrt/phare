import PhareCore
import SwiftUI

extension DrawerCardKind {
    /// Symbole SF de la carte (menu « Ajouter une carte » et réglages).
    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.75percent"
        case .network: "wifi"
        case .today: "calendar"
        case .agents: "sparkles"
        case .quota: "gauge.with.needle"
        case .shelf: "tray"
        case .clipboard: "doc.on.clipboard"
        }
    }
}

/// L'Aperçu en cours de modification, dans le tiroir : les vraies cartes, un « − » pour retirer, le glisser-déposer
/// pour réordonner, un appui pour changer la taille (quand la carte en accepte deux), et une tuile pour en ajouter.
/// Le tiroir ne tremble pas : les cartes se contentent de rétrécir un peu.
struct DrawerOverviewEditor: View {
    @Environment(DrawerModel.self) private var drawer
    @Environment(IslandModel.self) private var island
    let rows: [DrawerRow]
    let cards: [DrawerCard]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: DrawerLayout.spacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: DrawerLayout.spacing) {
                        ForEach(row.cards, id: \.id) { spec in
                            if let card = cards.first(where: { $0.id == spec.id }) {
                                editable(card).frame(height: spec.height)
                            }
                        }
                        if row.cards.count == 1, row.cards[0].size == .small { Color.clear.frame(maxWidth: .infinity) }
                    }
                    .frame(height: row.height)
                }
                addTile
            }
            .padding(DrawerSizing.editInset)
        }
        // Déposer sur le vide ramène la carte à la fin.
        .onDrop(of: [.plainText], delegate: ItemReorderDrop { move($0, before: nil) })
        .animation(.easeOut(duration: 0.2), value: island.drawerSetup)
    }

    private func move(_ raw: String, before target: DrawerCardKind?) {
        guard let kind = DrawerCardKind(rawValue: raw) else { return }
        drawer.edit(island) { $0.moveCard(kind, before: target) }
    }

    @ViewBuilder
    private func editable(_ card: DrawerCard) -> some View {
        if let kind = card.kind {
            let resizable = CardCatalog.allowedSizes(of: kind).count > 1
            card.content
                .allowsHitTesting(false)
                .scaleEffect(0.97)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottomTrailing) {
                    if resizable {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .padding(9)
                    }
                }
                .overlay(alignment: .topLeading) {
                    Button {
                        drawer.edit(island) { $0.removeCard(kind) }
                    } label: {
                        Image(systemName: "minus").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 18, height: 18).background(Circle().fill(Color(white: 0.4)))
                    }
                    .buttonStyle(.plain)
                    .offset(x: -3, y: -3)
                    .help("Retirer de la page")
                    .accessibilityLabel("Retirer de la page")
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if resizable { drawer.edit(island) { $0.toggleSize(of: kind) } }
                }
                .help(resizable ? String(localized: "Clic : changer la taille · glisser : déplacer") : "")
                .reorderable(id: kind.rawValue) { move($0, before: kind) }
        }
    }

    private var addTile: some View {
        let available = island.drawerSetup.availableCardsToAdd(isEnabled: FeatureSwitch.isEnabled)
        return Menu {
            ForEach(available, id: \.self) { kind in
                Button {
                    drawer.edit(island) { $0.addCard(kind) }
                } label: {
                    Label(kind.label, systemImage: kind.symbol)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                Text("Ajouter une carte").font(.system(size: 12))
            }
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity)
            .frame(height: DrawerSizing.editAddTile)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.white.opacity(0.35)))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(available.isEmpty)
        .opacity(available.isEmpty ? 0.4 : 1)
    }
}
