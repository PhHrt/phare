import PhareCore
import SwiftUI

/// Une page du tiroir qui ne vient pas de Phare : une autre édition de l'app l'ajoute au lancement
/// (`PhareHost.configuration`). Phare ne sait rien de ce qu'elle contient : il lui demande ses cartes pour une
/// hauteur disponible, et les pose dans sa grille, ses hauteurs et ses sous-pages habituelles.
@MainActor
public protocol DrawerPageSource: AnyObject {
    /// Identifiant stable, enregistré dans la mise en place du tiroir (ordre, page activée ou non).
    nonisolated var id: DrawerPageID { get }
    /// Nom affiché dans l'en-tête et dans les réglages.
    nonisolated var title: String { get }
    /// Vrai quand la page n'a rien à montrer : elle disparaît alors des points.
    var isEmpty: Bool { get }
    /// Les cartes de la page. Appelé à chaque composition du tiroir : ne lire que de l'état déjà en mémoire.
    func cards(availableHeight: CGFloat, now: Date) -> [DrawerCard]
    /// Des cartes que la page ajoute en tête de l'Aperçu de Phare (hors mode édition de l'Aperçu). Aucune par défaut.
    func overviewCards(availableHeight: CGFloat, now: Date) -> [DrawerCard]
    /// Le tiroir vient de s'ouvrir / de se fermer : c'est le moment de commencer / d'arrêter de rafraîchir.
    func drawerDidOpen()
    func drawerDidClose()
}

extension DrawerPageSource {
    public func overviewCards(availableHeight: CGFloat, now: Date) -> [DrawerCard] { [] }
    public func drawerDidOpen() {}
    public func drawerDidClose() {}
}

/// Un onglet de réglages ajouté par l'édition.
public struct PhareSettingsTab {
    public let id: String
    public let title: String
    public let systemImage: String
    public let content: @MainActor () -> AnyView

    public init(id: String, title: String, systemImage: String, content: @escaping @MainActor () -> AnyView) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }
}

/// Ce qu'une édition règle au lancement, avant `PhareApp.main()`. Sans réglage, c'est Phare classique.
public struct PhareConfiguration {
    /// Nom de l'app dans les menus.
    public var appName = "Phare"
    /// Pages ajoutées au tiroir, placées devant celles de Phare.
    public var pageSources: [any DrawerPageSource] = []
    public var theme: PhareTheme = .classic
    public var settingsTabs: [PhareSettingsTab] = []
    /// Langue de l'app tant que l'utilisateur n'en a pas choisi une dans les réglages (« fr ») ; nil : celle du Mac.
    /// Chaque app a ses propres préférences : sans cela une nouvelle édition s'afficherait dans la langue du Mac.
    public var defaultLanguage: String?

    public init(
        appName: String = "Phare", pageSources: [any DrawerPageSource] = [], theme: PhareTheme = .classic,
        settingsTabs: [PhareSettingsTab] = [], defaultLanguage: String? = nil
    ) {
        self.defaultLanguage = defaultLanguage
        self.appName = appName
        self.pageSources = pageSources
        self.theme = theme
        self.settingsTabs = settingsTabs
    }
}

/// La configuration de l'édition qui tourne. À poser une fois, au lancement, avant `PhareApp.main()` ; elle ne
/// change plus ensuite (d'où l'accès libre depuis les réglages, qui se lisent hors du fil principal).
public enum PhareHost {
    nonisolated(unsafe) public static var configuration = PhareConfiguration()

    /// Point d'extension : reçoit chaque ouverture du tiroir et chaque page restée affichée au moins 1 s (jamais
    /// de contenu). Rien en édition de l'Aperçu ni pendant une capture de débogage. À poser au lancement.
    @MainActor public static var onDrawerEvent: ((DrawerEvent) -> Void)?

    /// Point d'extension : change la page du tiroir (une carte d'une édition qui en mène à une autre). Branché sur le
    /// tiroir par son contrôleur ; sans effet si la page n'est pas disponible ou si le tiroir n'existe pas encore.
    @MainActor public static var drawerPageRequest: ((DrawerPageID) -> Void)?

    @MainActor public static func showDrawerPage(_ id: DrawerPageID) { drawerPageRequest?(id) }

    static var appName: String { configuration.appName }
    static var theme: PhareTheme { configuration.theme }
    static var sources: [any DrawerPageSource] { configuration.pageSources }
    static var extraPageIDs: [DrawerPageID] { sources.map(\.id) }

    static func source(for id: DrawerPageID) -> (any DrawerPageSource)? {
        sources.first { $0.id == id }
    }

    /// Le réglage d'origine du tiroir pour cette édition.
    static var standardSetup: DrawerSetup { DrawerSetup.standard(extraPages: extraPageIDs) }

    /// Nom d'une page : celle de Phare, ou celle d'une source ajoutée.
    static func title(of id: DrawerPageID) -> String {
        DrawerPage(id: id)?.title ?? source(for: id)?.title ?? id.rawValue
    }

    @MainActor static func drawerOpened() { sources.forEach { $0.drawerDidOpen() } }
    @MainActor static func drawerClosed() { sources.forEach { $0.drawerDidClose() } }
}

/// Les couleurs qui distinguent une édition d'une autre. Phare classique garde les siennes (`classic`).
public struct PhareTheme: Sendable {
    /// Action principale : teinte du bouton, interrupteurs des réglages.
    public var accent: Color
    /// Texte posé sur l'accent.
    public var onAccent: Color
    /// Lueur autour du bouton principal (nil : aucune).
    public var glow: Color?
    /// « Maintenant », « en cours », « prochain ».
    public var inProgress: Color
    /// Retard, attente.
    public var late: Color

    public init(accent: Color, onAccent: Color, glow: Color?, inProgress: Color, late: Color) {
        self.accent = accent
        self.onAccent = onAccent
        self.glow = glow
        self.inProgress = inProgress
        self.late = late
    }

    /// Les couleurs d'origine de Phare.
    public static let classic = PhareTheme(
        accent: .accentColor, onAccent: .white, glow: nil, inProgress: .cyan, late: .orange)
}

private struct PhareThemeKey: EnvironmentKey {
    static let defaultValue = PhareTheme.classic
}

extension EnvironmentValues {
    public var phareTheme: PhareTheme {
        get { self[PhareThemeKey.self] }
        set { self[PhareThemeKey.self] = newValue }
    }
}
