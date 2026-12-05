import IslandCore
import Observation
import SwiftUI

/// État du tiroir, à part de l'île : l'ouvrir ou le fermer ne touche jamais à `IslandModel`.
@MainActor
@Observable
final class DrawerModel {
    /// Vrai quand le tiroir est (ou glisse vers) sa position ouverte ; faux : hors de l'écran.
    var shown = false
    var page: DrawerPage = .overview
    var side: DrawerSide = .right
}

/// Marge transparente autour du tiroir dans sa fenêtre : la place de l'ombre.
enum DrawerMetrics {
    static let shadowMargin: CGFloat = 28
}

/// Le contenu de la fenêtre : le tiroir, qui glisse depuis son bord.
struct DrawerRoot: View {
    @Environment(DrawerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Distance à parcourir pour sortir de l'écran : largeur + écart au bord + marge d'ombre.
        let hidden = DrawerGeometry.width + DrawerGeometry.inset + DrawerMetrics.shadowMargin
        DrawerView()
            .padding(DrawerMetrics.shadowMargin)
            .offset(x: reduceMotion || model.shown ? 0 : (model.side == .right ? hidden : -hidden))
            .opacity(!reduceMotion || model.shown ? 1 : 0)
    }
}

/// Le tiroir : verre, en-tête (nom de la page et points), puis la page.
struct DrawerView: View {
    @Environment(DrawerModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .top) {
                page(model.page)
                    .id(model.page)
                    .transition(.opacity)
            }
            .animation(.easeOut(duration: 0.18), value: model.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(width: DrawerGeometry.width)
        .frame(maxHeight: .infinity)
        .background(DrawerGlass())
    }

    private var header: some View {
        HStack {
            Text(model.page.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
            Spacer()
            HStack(spacing: 4) {
                ForEach(DrawerPage.allCases, id: \.self) { p in
                    Button { model.page = p } label: {
                        Circle()
                            .fill(.white.opacity(p == model.page ? 0.9 : 0.28))
                            .frame(width: 6, height: 6)
                            .padding(4) // zone de clic plus large que le point
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(p.title)
                    .accessibilityLabel(p.title)
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 12)
    }

    /// Pages provisoires : des cadres vides. Les vraies cartes s'y posent via `DrawerCardGrid`.
    @ViewBuilder
    private func page(_ page: DrawerPage) -> some View {
        switch page {
        case .overview:
            DrawerCardGrid(cards: [
                DrawerCard(spec: .init(id: 0, size: .wide, height: 120)) { DrawerCardFrame(label: "Carte large") },
                DrawerCard(spec: .init(id: 1, size: .small, height: 110)) { DrawerCardFrame(label: "Carte") },
                DrawerCard(spec: .init(id: 2, size: .small, height: 110)) { DrawerCardFrame(label: "Carte") },
                DrawerCard(spec: .init(id: 3, size: .wide, height: 150)) { DrawerCardFrame(label: "Carte large") },
            ])
        case .agents:
            DrawerCardGrid(cards: [
                DrawerCard(spec: .init(id: 0, size: .wide, height: 160)) { DrawerCardFrame(label: "Sessions") },
                DrawerCard(spec: .init(id: 1, size: .wide, height: 120)) { DrawerCardFrame(label: "Quota") },
            ])
        case .library:
            DrawerCardGrid(cards: [
                DrawerCard(spec: .init(id: 0, size: .wide, height: 170)) { DrawerCardFrame(label: "Étagère") },
                DrawerCard(spec: .init(id: 1, size: .small, height: 100)) { DrawerCardFrame(label: "Carte") },
                DrawerCard(spec: .init(id: 2, size: .small, height: 100)) { DrawerCardFrame(label: "Carte") },
            ])
        }
    }
}

/// Une carte à poser dans la grille : sa taille et sa hauteur (pour `DrawerLayout`), et son contenu.
struct DrawerCard: Identifiable {
    let spec: DrawerCardSpec
    let content: AnyView
    var id: Int { spec.id }

    init<Content: View>(spec: DrawerCardSpec, @ViewBuilder content: () -> Content) {
        self.spec = spec
        self.content = AnyView(content())
    }
}

/// Grille de deux colonnes : range les cartes en rangées avec `DrawerLayout` (9 pt d'écart).
/// La pagination à la hauteur disponible (`DrawerLayout.pack`) se branchera ici à l'étape suivante.
struct DrawerCardGrid: View {
    let cards: [DrawerCard]

    var body: some View {
        let byID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        let rows = DrawerLayout.rows(of: cards.map(\.spec))
        VStack(spacing: DrawerLayout.spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: DrawerLayout.spacing) {
                    ForEach(row.cards, id: \.id) { spec in
                        byID[spec.id]?.content
                            .frame(maxWidth: .infinity)
                            .frame(height: spec.height)
                    }
                    if row.cards.count == 1, row.cards[0].size == .small { Color.clear.frame(maxWidth: .infinity) }
                }
                .frame(height: row.height)
            }
        }
    }
}

/// Conteneur d'une carte : coins de 14 pt, verre un peu plus clair, petit libellé gris en haut.
struct DrawerCardFrame<Content: View>: View {
    let label: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            content
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
    }
}

extension DrawerCardFrame where Content == EmptyView {
    init(label: LocalizedStringKey) {
        self.init(label: label) { EmptyView() }
    }
}

/// Le verre de l'île (variante « Verre ») : verre clair teinté, ombre douce, liseré de lumière, reflet intérieur.
struct DrawerGlass: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DrawerGeometry.cornerRadius, style: .continuous)
        ZStack {
            Color.clear
                .glassEffect(.regular.tint(.black.opacity(0.06)), in: shape)
                .shadow(color: .black.opacity(0.28), radius: 22, y: 10)
            shape.stroke(LinearGradient(stops: [.init(color: .white.opacity(0.06), location: 0),
                                                .init(color: .white.opacity(0.14), location: 0.3),
                                                .init(color: .white.opacity(0.28), location: 1)],
                                        startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
            LinearGradient(stops: [.init(color: .white.opacity(0.07), location: 0),
                                   .init(color: .white.opacity(0), location: 0.5)],
                           startPoint: .top, endPoint: .bottom)
                .clipShape(shape)
                .allowsHitTesting(false)
        }
    }
}
