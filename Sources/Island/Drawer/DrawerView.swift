import IslandCore
import Observation
import SwiftUI

/// État du tiroir, à part de l'île : l'ouvrir ou le fermer ne touche jamais à `IslandModel`.
@MainActor
@Observable
final class DrawerModel {
    /// Vrai quand le tiroir est (ou glisse vers) sa position ouverte ; faux : hors de l'écran.
    var shown = false
    var page: DrawerPage = .overview {
        didSet { if page != oldValue { subpage = 0 } }
    }
    /// Page dans la section (une section dont les cartes ne tiennent pas s'étend sur plusieurs pages).
    var subpage = 0
    var side: DrawerSide = .right

    /// Bibliothèque : texte cherché, vide à chaque ouverture.
    var query = ""
    /// Vrai quand l'utilisateur a cliqué dans le champ de recherche : la fenêtre prend alors le clavier.
    var searching = false
    /// Vrai quand la fenêtre est effectivement devenue la fenêtre clavier (le champ peut prendre le focus).
    var keyboardActive = false
    /// Échap dans le champ : ferme le tiroir (branché sur le contrôleur).
    @ObservationIgnored var requestClose: () -> Void = {}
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

/// Le tiroir : verre, en-tête (nom de la page et points), puis la page. Le contenu se recompose chaque minute
/// (l'heure change ce qui est « en cours ») et à chaque changement des données de l'app.
struct DrawerView: View {
    /// Marges verticales du tiroir (haut et bas) et hauteur de l'en-tête (ligne de 20 + 12 dessous).
    static let verticalPadding: CGFloat = 14
    static let headerHeight: CGFloat = 20 + 12

    var body: some View {
        GeometryReader { geo in
            let available = max(0, geo.size.height - 2 * Self.verticalPadding - Self.headerHeight)
            TimelineView(.everyMinute) { context in
                DrawerPages(now: context.date, availableHeight: available)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: DrawerGeometry.width)
        .frame(maxHeight: .infinity)
        .background(DrawerGlass())
    }
}

/// Une page à l'écran : les rangées de cartes que `DrawerLayout.pack` a fait tenir dans la hauteur.
struct DrawerPageContent: Identifiable {
    let section: DrawerPage
    let index: Int
    let rows: [DrawerRow]
    let cards: [Int: DrawerCard]
    var id: String { "\(section.rawValue)-\(index)" }
}

/// En-tête et page courante. Les sections dont les cartes ne tiennent pas se prolongent sur une page de plus :
/// les points comptent toutes les pages réelles.
struct DrawerPages: View {
    @Environment(DrawerModel.self) private var model
    @Environment(IslandModel.self) private var island
    let now: Date
    let availableHeight: CGFloat

    var body: some View {
        let pages = DrawerCards.pages(island: island, now: now, availableHeight: availableHeight)
        let current = Self.currentIndex(in: pages, section: model.page, subpage: model.subpage)
        VStack(spacing: 0) {
            header(pages: pages, current: current)
            ZStack(alignment: .top) {
                if pages.indices.contains(current) {
                    DrawerCardGrid(rows: pages[current].rows, cards: pages[current].cards)
                        .id(pages[current].id)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.18), value: pages.indices.contains(current) ? pages[current].id : "")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, DrawerView.verticalPadding)
    }

    /// Page à l'écran : la sous-page demandée de la section (ramenée à la dernière si la section a raccourci).
    static func currentIndex(in pages: [DrawerPageContent], section: DrawerPage, subpage: Int) -> Int {
        let ofSection = pages.indices.filter { pages[$0].section == section }
        guard let first = ofSection.first else { return 0 }
        return first + min(max(subpage, 0), ofSection.count - 1)
    }

    private func header(pages: [DrawerPageContent], current: Int) -> some View {
        HStack {
            Text(model.page.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
            Spacer()
            HStack(spacing: 4) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { i, p in
                    Button {
                        model.page = p.section
                        model.subpage = p.index
                    } label: {
                        Circle()
                            .fill(.white.opacity(i == current ? 0.9 : 0.28))
                            .frame(width: 6, height: 6)
                            .padding(4) // zone de clic plus large que le point
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(p.section.title)
                    .accessibilityLabel(p.section.title)
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 20)
        .padding(.bottom, 12)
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

/// Grille de deux colonnes : pose les rangées déjà réparties par `DrawerLayout` (9 pt d'écart).
/// Les cartes apparaissent l'une après l'autre à l'ouverture du tiroir.
struct DrawerCardGrid: View {
    let rows: [DrawerRow]
    let cards: [Int: DrawerCard]

    var body: some View {
        let order = rows.flatMap(\.cards).map(\.id)
        VStack(spacing: DrawerLayout.spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: DrawerLayout.spacing) {
                    ForEach(row.cards, id: \.id) { spec in
                        cards[spec.id]?.content
                            .frame(maxWidth: .infinity)
                            .frame(height: spec.height)
                            .drawerStagger(order.firstIndex(of: spec.id) ?? 0)
                    }
                    if row.cards.count == 1, row.cards[0].size == .small { Color.clear.frame(maxWidth: .infinity) }
                }
                .frame(height: row.height)
            }
        }
    }
}

/// Apparition échelonnée (≈ 30 ms par carte) quand le tiroir s'ouvre ; sans mouvement, un simple fondu.
private struct DrawerStagger: ViewModifier {
    @Environment(DrawerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int

    func body(content: Content) -> some View {
        let shown = model.shown
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .animation(shown ? .easeOut(duration: reduceMotion ? 0.2 : 0.28).delay(reduceMotion ? 0 : 0.03 * Double(index))
                             : .easeOut(duration: 0.15), value: shown)
    }
}

extension View {
    fileprivate func drawerStagger(_ index: Int) -> some View { modifier(DrawerStagger(index: index)) }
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
                .frame(height: 14)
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
