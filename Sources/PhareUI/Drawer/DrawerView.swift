import Observation
import PhareCore
import SwiftUI

/// État du tiroir, à part de l'île : l'ouvrir ou le fermer ne touche jamais à `IslandModel`.
@MainActor
@Observable
final class DrawerModel {
    /// Vrai quand le tiroir est (ou glisse vers) sa position ouverte ; faux : hors de l'écran.
    var shown = false
    /// Contenu construit seulement pendant que la fenêtre est à l'écran : fermé, le tiroir ne suit plus les données
    /// de l'île (il se recomposait jusqu'à 50 fois par seconde, invisible).
    var mounted = false
    /// Une édition qui ajoute des pages ouvre d'abord sur la première (sinon : l'Aperçu).
    /// Section demandée (par la commande de debug, le dépôt d'un fichier, un point) : la page affichée est celle
    /// qui contient cette section (les sections tiennent ensemble quand elles tiennent).
    var page: DrawerPageID = PhareHost.sources.first?.id ?? .overview {
        didSet {
            if page != oldValue {
                subpage = 0
                onSectionChange(page)
            }
        }
    }
    /// Page dans la section (une section dont les cartes ne tiennent pas s'étend sur plusieurs pages).
    var subpage = 0
    var side: DrawerSide = .right

    /// Zone visible de l'écran où le tiroir s'ouvre (en coordonnées d'écran), fixée à l'ouverture.
    var visibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
    /// Hauteur d'écran où le tiroir est centré à l'ouverture (le pointeur, ou le milieu de l'écran).
    var anchorY: CGFloat = 450
    /// Hauteur du verre : l'en-tête, les cartes et les marges. Animée quand le contenu change.
    var glassHeight: CGFloat = 400
    /// Hauteur naturelle du contenu de la Bibliothèque (recherche comprise), mesurée par sa vue.
    var libraryContentHeight: CGFloat = 0

    /// Cadre maximal (toute la hauteur) : celui de la fenêtre, ombre en moins.
    var fullFrame: CGRect { DrawerGeometry.frame(visibleFrame: visibleFrame, side: side) }
    /// Cadre du verre, en coordonnées d'écran : sa hauteur, centrée sur `anchorY`, gardée dans l'écran.
    var glassFrame: CGRect {
        DrawerGeometry.frame(visibleFrame: visibleFrame, side: side, height: glassHeight, centerY: anchorY)
    }

    /// Bibliothèque : texte cherché, vide à chaque ouverture.
    var query = ""
    /// Vrai quand l'utilisateur a cliqué dans le champ de recherche : la fenêtre prend alors le clavier.
    var searching = false
    /// Vrai quand la fenêtre est effectivement devenue la fenêtre clavier (le champ peut prendre le focus).
    var keyboardActive = false
    /// Échap dans le champ : ferme le tiroir (branché sur le contrôleur).
    @ObservationIgnored var requestClose: () -> Void = {}

    // MARK: Édition de l'Aperçu

    /// Vrai pendant que l'Aperçu se modifie (crayon) : le tiroir ne se referme pas quand le pointeur part.
    var editingOverview = false {
        didSet { if editingOverview != oldValue { onEditingChange(editingOverview) } }
    }
    /// Branchés sur le contrôleur (compte d'usage) : la section affichée change ; l'édition commence ou finit.
    @ObservationIgnored var onSectionChange: (DrawerPageID) -> Void = { _ in }
    @ObservationIgnored var onEditingChange: (Bool) -> Void = { _ in }
    /// Ce qu'on peut annuler dans la séance d'édition en cours ; vidé à « OK » et à la fermeture.
    private(set) var history = EditHistory<DrawerSetup>()

    /// La fenêtre doit prendre le clavier : recherche en cours, ou édition (Échap = OK).
    var needsKeyboard: Bool { searching || editingOverview }

    func startEditing() {
        history.clear()
        editingOverview = true
    }

    func finishEditing() {
        editingOverview = false
        history.clear()
    }

    /// Modifie la mise en place du tiroir en gardant de quoi annuler.
    func edit(_ island: IslandModel, _ change: (inout DrawerSetup) -> Void) {
        let before = island.drawerSetup
        var after = before
        change(&after)
        island.drawerSetup = after
        history.record(before: before, after: after)
    }

    /// Annule la dernière modification de la séance.
    func undo(_ island: IslandModel) {
        if let previous = history.undo() { island.drawerSetup = previous }
    }
}

/// Marge transparente autour du tiroir dans sa fenêtre : la place de l'ombre.
enum DrawerMetrics {
    static let shadowMargin: CGFloat = 28
}

/// Le contenu de la fenêtre : le tiroir, qui glisse depuis son bord. La fenêtre fait toute la hauteur, le verre
/// n'a que celle de son contenu et se place à la hauteur voulue dedans.
struct DrawerRoot: View {
    @Environment(DrawerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Distance à parcourir pour sortir de l'écran : largeur + écart au bord + marge d'ombre.
        let hidden = DrawerGeometry.width + DrawerGeometry.inset + DrawerMetrics.shadowMargin
        let glass = model.glassFrame
        ZStack(alignment: .top) {
            if model.mounted {
                DrawerView()
                    .frame(height: glass.height)
                    .offset(y: model.fullFrame.maxY - glass.maxY)
            }
        }
        .padding(DrawerMetrics.shadowMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .offset(x: reduceMotion || model.shown ? 0 : (model.side == .right ? hidden : -hidden))
        .opacity(!reduceMotion || model.shown ? 1 : 0)
    }
}

/// Le tiroir : verre, en-tête (nom de la page et points), puis la page. Le contenu se recompose chaque minute
/// (l'heure change ce qui est « en cours ») et à chaque changement des données de l'app.
struct DrawerView: View {
    @Environment(DrawerModel.self) private var model
    /// Marges verticales du tiroir (haut et bas) et hauteur de l'en-tête (ligne de 20 + 12 dessous).
    static let verticalPadding: CGFloat = 14
    static let headerHeight: CGFloat = 20 + 12
    /// Tout ce qui n'est pas des cartes : en-tête et marges.
    static let chrome = 2 * verticalPadding + headerHeight

    var body: some View {
        TimelineView(.everyMinute) { context in
            DrawerPageView(now: context.date, availableHeight: max(0, model.fullFrame.height - Self.chrome))
        }
        .glassLegibility()
        .padding(.horizontal, 14)
        .frame(width: DrawerGeometry.width)
        .background(DrawerGlass())
    }
}

/// Une page à l'écran : les rangées de cartes que `DrawerLayout.pack` a fait tenir dans la hauteur. Une page
/// réunit une ou plusieurs sections ; `group` numérote les pages issues du même groupe de sections.
struct DrawerPageContent: Identifiable {
    let sections: [DrawerPageID]
    let group: Int
    let index: Int
    let rows: [DrawerRow]
    let cards: [Int: DrawerCard]
    var id: String { "\(group)-\(index)" }
    /// Titre de la première section.
    var title: String { sections.first.map { PhareHost.title(of: $0) } ?? "" }
    var height: CGFloat { DrawerLayout.height(of: rows) }
}

/// En-tête et page courante. Les sections se réunissent quand elles tiennent ensemble ; celles dont les cartes ne
/// tiennent pas se prolongent sur une page de plus. Les points n'apparaissent que s'il y a plusieurs pages.
struct DrawerPageView: View {
    @Environment(DrawerModel.self) private var model
    @Environment(IslandModel.self) private var island
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let now: Date
    let availableHeight: CGFloat

    var body: some View {
        let pages = DrawerCards.pages(
            island: island, now: now, availableHeight: availableHeight,
            libraryContent: model.libraryContentHeight)
        let current = Self.currentIndex(in: pages, section: model.page, subpage: model.subpage)
        let editing = model.editingOverview
        // Édition : les vraies cartes de l'Aperçu, toutes sur une page qui défile si elle ne tient pas.
        let editCards =
            editing ? DrawerCards.editingCards(island: island, now: now, availableHeight: availableHeight) : []
        let editRows = DrawerLayout.rows(of: editCards.map(\.spec))
        let height =
            editing
            ? DrawerView.chrome + DrawerSizing.overviewEditor(rows: editRows, availableHeight: availableHeight)
            : DrawerCards.glassHeight(pages: pages, availableHeight: availableHeight)
        let showsPencil = !editing && pages.indices.contains(current) && pages[current].sections.contains(.overview)
        VStack(spacing: 0) {
            if editing {
                editHeader
            } else {
                header(pages: pages, current: current, showsPencil: showsPencil)
            }
            ZStack(alignment: .top) {
                if editing {
                    DrawerOverviewEditor(rows: editRows, cards: editCards)
                        .transition(.opacity)
                } else if pages.indices.contains(current) {
                    DrawerCardGrid(rows: pages[current].rows, cards: pages[current].cards)
                        .id(pages[current].id)
                        .transition(.opacity)
                }
            }
            .animation(
                .easeOut(duration: 0.18),
                value: editing ? "edit" : (pages.indices.contains(current) ? pages[current].id : "")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, DrawerView.verticalPadding)
        // Le verre suit la hauteur du contenu (une session apparaît, on change de page, la recherche filtre).
        .onChange(of: height, initial: true) { _, new in
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.1)) {
                model.glassHeight = new
            }
        }
    }

    /// Page à l'écran : la première qui contient la section demandée, plus la sous-page (ramenée à la dernière
    /// si le groupe a raccourci).
    static func currentIndex(in pages: [DrawerPageContent], section: DrawerPageID, subpage: Int) -> Int {
        guard let first = pages.firstIndex(where: { $0.sections.contains(section) }) else { return 0 }
        let count = pages.filter { $0.group == pages[first].group }.count
        let start = pages.firstIndex { $0.group == pages[first].group } ?? first
        return start + min(max(subpage, 0), count - 1)
    }

    /// En-tête du mode édition : titre, annuler la dernière modification, OK (ou Échap).
    private var editHeader: some View {
        HStack(spacing: 8) {
            Text("Modifier l'aperçu")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
            Spacer()
            Button {
                model.undo(island)
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(model.history.canUndo ? 0.85 : 0.3))
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!model.history.canUndo)
            .help("Annuler la dernière modification")
            .accessibilityLabel("Annuler la dernière modification")
            Button("OK") {
                withAnimation(.easeOut(duration: 0.18)) { model.finishEditing() }
            }
            .buttonStyle(PrimaryGlassButtonStyle())
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 4)
        .frame(height: 20)
        .padding(.bottom, 12)
    }

    /// En-tête : titre, crayon (Aperçu à l'écran ; à la place de ↶ et OK du mode édition) et points des pages.
    private func header(pages: [DrawerPageContent], current: Int, showsPencil: Bool) -> some View {
        HStack {
            Text(pages.indices.contains(current) ? pages[current].title : PhareHost.title(of: model.page))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
            Spacer()
            if showsPencil {
                Button {
                    model.startEditing()
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 24, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Modifier la page")
                .accessibilityLabel("Modifier la page")
            }
            if pages.count > 1 {
                HStack(spacing: 4) {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { i, p in
                        Button {
                            model.page = p.sections[0]
                            model.subpage = p.index
                        } label: {
                            Circle()
                                .fill(.white.opacity(i == current ? 0.9 : 0.28))
                                .frame(width: 6, height: 6)
                                .padding(4)  // zone de clic plus large que le point
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(p.title)
                        .accessibilityLabel(p.title)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 20)
        .padding(.bottom, 12)
    }
}

/// Une carte à poser dans la grille : sa taille et sa hauteur (pour `DrawerLayout`), et son contenu.
public struct DrawerCard: Identifiable {
    public let spec: DrawerCardSpec
    let content: AnyView
    /// La carte de l'Aperçu que celle-ci représente (le mode édition en a besoin) ; nil pour les autres.
    let kind: DrawerCardKind?
    public var id: Int { spec.id }

    public init<Content: View>(spec: DrawerCardSpec, kind: DrawerCardKind? = nil, @ViewBuilder content: () -> Content) {
        self.spec = spec
        self.kind = kind
        self.content = AnyView(content())
    }

    private init(spec: DrawerCardSpec, kind: DrawerCardKind?, view: AnyView) {
        self.spec = spec
        self.kind = kind
        self.content = view
    }

    /// La même carte, sous un autre numéro et à une autre hauteur (pour réunir des sections sans collision d'ids).
    func with(id: Int, height: CGFloat) -> DrawerCard {
        DrawerCard(spec: .init(id: id, size: spec.size, height: height), kind: kind, view: content)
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
            .animation(
                shown
                    ? .easeOut(duration: reduceMotion ? 0.2 : 0.28).delay(reduceMotion ? 0 : 0.03 * Double(index))
                    : .easeOut(duration: 0.15), value: shown)
    }
}

extension View {
    fileprivate func drawerStagger(_ index: Int) -> some View { modifier(DrawerStagger(index: index)) }
}

/// Conteneur d'une carte : coins de 14 pt, verre un peu plus clair, petit libellé gris en haut.
public struct DrawerCardFrame<Content: View>: View {
    let label: LocalizedStringKey
    let trailing: String?
    @ViewBuilder var content: Content

    /// `trailing` : une courte mention à droite du libellé (« vu à 15:40 »).
    public init(label: LocalizedStringKey, trailing: String? = nil, @ViewBuilder content: () -> Content) {
        self.label = label
        self.trailing = trailing
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Le tiroir est toujours sur verre sombre : un blanc franc à 70 %, plus lisible que le gris secondaire.
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                if let trailing {
                    Spacer(minLength: 4)
                    Text(trailing)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.38))
                        .lineLimit(1)
                }
            }
            .frame(height: 14)
            // Pas d'espaceur en bas : il ajouterait l'écart de la pile (6 pt) à la hauteur prévue, et la carte,
            // trop haute, déborderait de sa place. Le cadre ci-dessous la cale déjà en haut.
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardPlate())
    }
}

/// Fond d'une carte : une plaque plus sombre que le verre, qui garde le texte lisible quel que soit le fond,
/// bordée d'un filet de lumière pour rester une carte.
private struct CardPlate: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        shape.fill(.black.opacity(0.22))
            .overlay(shape.strokeBorder(.white.opacity(0.10), lineWidth: 0.5))
    }
}

extension DrawerCardFrame where Content == EmptyView {
    public init(label: LocalizedStringKey) {
        self.init(label: label) { EmptyView() }
    }
}

/// Le verre de l'île (variante « Verre ») : verre clair teinté, ombre douce, liseré de lumière, reflet intérieur.
struct DrawerGlass: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DrawerGeometry.cornerRadius, style: .continuous)
        LiquidGlassBackground(shape: shape)
    }
}
