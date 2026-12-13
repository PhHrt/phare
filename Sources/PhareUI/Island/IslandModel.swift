import AppKit
import Observation
import PhareCore
import SwiftUI

/// Ce que l'île affiche : un seul état partagé, observé par les vues SwiftUI.
/// Les providers écrivent dedans (toujours sur le main thread), le coordinateur gère les toasts.
@MainActor
@Observable
final class IslandModel {
    enum Mode: Equatable { case idle, compact, expanded, prompter }

    // Géométrie de l'encoche de l'écran courant.
    var notch = NotchMetrics.fallback

    // Interaction
    var isExpanded = false {
        // L'aperçu caméra ne survit jamais à la fermeture de l'île.
        didSet {
            if !isExpanded {
                cameraPreviewOn = false
                textEntry = nil
                page = .general(0)
            }
        }
    }
    var isHovering = false
    /// Ouvre la fenêtre des réglages (action SwiftUI, branchée par la vue de l'île).
    @ObservationIgnored var openSettingsWindow: () -> Void = {}
    /// Commande de debug `hold` : l'île reste ouverte même si la souris s'en va (captures d'écran).
    @ObservationIgnored var debugHold = false

    /// Commande de debug `layout-demo:…` : contenu fictif pour vérifier la mise en page dans toutes les
    /// configurations. Pendant la démo, l'île lit ce contenu ; les providers continuent de mettre à jour l'état
    /// réel, qui revient dès la fin de la démo.
    struct LayoutDemo {
        var nowPlaying: NowPlaying?
        var agentSessions: [AgentSession] = []
        var agendaEvent: AgendaEvent?
        var agendaTasks: [AgendaTask] = []
        var claudeUsage: ClaudeUsage?
        var flight: FlightBriefing?
        var todayEvents: [AgendaEvent] = []
    }
    var layoutDemo: LayoutDemo?
    /// Taille réelle de chaque colonne du Général, mesurée pendant une démo (comparée à la hauteur prévue).
    @ObservationIgnored var measuredColumns: [GeneralColumn: CGSize] = [:]

    // Données des providers
    var realNowPlaying: NowPlaying?
    var battery: BatteryState?
    var lyrics: Lyrics?
    var weather: WeatherReport?
    var isFocusActive = false
    var isLocked = false
    var lockHeadphoneBattery: HeadphoneBattery?
    var audio = AudioOutputState()

    // Activité de Claude Code (hooks), affichée en vue ouverte tant qu'elle est récente.
    // Sessions Claude Code récentes (une ligne chacune), décisions attendues d'abord.
    var realAgentSessions: [AgentSession] = []
    var realAllAgentSessions: [AgentSession] = []
    @ObservationIgnored var jumpToSession: (AgentSession) -> Void = { _ in }

    // Agenda et Rappels (EventKit) : réunion en cours ou suivante, rappels du jour.
    var agendaEvent: AgendaEvent? {
        get {
            if let layoutDemo { return layoutDemo.agendaEvent }
            return realAgendaEvent
        }
        set { realAgendaEvent = newValue }
    }
    var realAgendaEvent: AgendaEvent?
    /// Réunions à heure fixe du reste de la journée (celle en cours comprise), pour le tiroir.
    var todayEvents: [AgendaEvent] {
        get {
            if let layoutDemo { return layoutDemo.todayEvents }
            return realTodayEvents
        }
        set { realTodayEvents = newValue }
    }
    var realTodayEvents: [AgendaEvent] = []
    var agendaTasks: [AgendaTask] {
        get {
            if let layoutDemo { return layoutDemo.agendaTasks }
            return realAgendaTasks
        }
        set { realAgendaTasks = newValue }
    }
    var realAgendaTasks: [AgendaTask] = []
    var calendarAccess: AgendaProvider.Access = .unknown
    var remindersAccess: AgendaProvider.Access = .unknown
    @ObservationIgnored var completeTask: (AgendaTask) -> Void = { _ in }

    // Étagère : fichiers déposés sur l'île (chemins, pas de copies).
    var shelfItems: [ShelfItem] = []
    /// Vrai pendant qu'un fichier est glissé au-dessus de l'île : elle s'ouvre et montre la zone de dépôt.
    var shelfTargeted = false
    /// Ouvre le tiroir sur la Bibliothèque (branché sur le tiroir) : après un dépôt sur l'île.
    @ObservationIgnored var openLibraryDrawer: () -> Void = {}
    @ObservationIgnored var addToShelf: ([URL]) -> Void = { _ in }
    @ObservationIgnored var removeFromShelf: (ShelfItem) -> Void = { _ in }
    @ObservationIgnored var clearShelf: () -> Void = {}
    @ObservationIgnored var airDropShelf: () -> Void = {}
    @ObservationIgnored var sendShelfToPhone: () -> Void = {}

    // Micro et caméra (visio).
    var callDevices = CallDevices()
    var cameraPreviewOn = false
    @ObservationIgnored var toggleMicMute: () -> Void = {}

    // Quota de l'abonnement Claude (5 heures, 7 jours), relayé par la ligne d'état de Claude Code.
    var claudeUsage: ClaudeUsage? {
        get {
            if let layoutDemo { return layoutDemo.claudeUsage }
            return realClaudeUsage
        }
        set { realClaudeUsage = newValue }
    }
    var realClaudeUsage: ClaudeUsage?

    // Raccourcis Apple lancés depuis l'île (état par nom, le temps de l'exécution).
    var shortcutStates: [String: ShortcutRunState] = [:]
    @ObservationIgnored var runShortcut: (String) -> Void = { _ in }

    // Prompteur : le texte défile juste sous la caméra, l'île reste ouverte jusqu'à ce qu'on l'arrête.
    var prompterOn = false
    var prompter = PrompterClock()
    /// Hauteur de défilement possible, mesurée par la vue du texte.
    var prompterMaxOffset: Double = 0

    // Demande d'autorisation d'un agent IA en attente de réponse (carte en haut de la vue ouverte).
    var pendingPermission: PermissionRequest? {
        // Claude attend une réponse : l'île s'ouvre sur sa page.
        didSet {
            if pendingPermission != nil, oldValue == nil { actionSweep &+= 1 }
            if pendingPermission != nil, oldValue == nil { page = claudeInline ? .general(0) : .claude }
        }
    }
    @ObservationIgnored var respondToPermission: (PermissionRequest, PermissionDecision) -> Void = { _, _ in }
    /// Réponses aux questions à choix (par texte de question), ou « répondre dans le terminal ».
    @ObservationIgnored var answerQuestions: (PermissionRequest, [String: String]) -> Void = { _, _ in }
    @ObservationIgnored var answerInTerminal: (PermissionRequest) -> Void = { _ in }
    /// Alerte d'un agent qui ne laisse pas répondre (Gemini) : l'écarter, ou revenir à sa session.
    @ObservationIgnored var dismissNotice: (PermissionRequest) -> Void = { _ in }
    /// Plan de Claude Code : accepté, ou à revoir avec une remarque.
    @ObservationIgnored var approvePlan: (PermissionRequest) -> Void = { _ in }
    @ObservationIgnored var revisePlan: (PermissionRequest, String) -> Void = { _, _ in }

    // Processeur, mémoire, réseau (mesurés seulement pendant que l'île ou le tiroir est ouvert).
    var systemStats: SystemStats?
    /// Le tiroir est ouvert : les mesures tournent pour lui aussi (posé par `DrawerController`).
    var drawerOpen = false

    // Prochain vol de l'agenda et son avis météo (METAR/TAF contre les minima élève).
    var flight: FlightBriefing? {
        get {
            if let layoutDemo { return layoutDemo.flight }
            return realFlight
        }
        set { realFlight = newValue }
    }
    var realFlight: FlightBriefing?

    // Saisie au clavier dans l'île (l'île accepte le clavier seulement pendant ce temps).
    enum TextEntry: Equatable { case inbox, clipboard, planFeedback }
    var textEntry: TextEntry?
    @ObservationIgnored var addInboxTask: (QuickTask) -> Bool = { _ in false }
    @ObservationIgnored var reminderListNames: () -> [String] = { [] }

    // Historique du presse-papiers (en mémoire seulement).
    var clipboardItems: [ClipboardHistory.Item] = []
    @ObservationIgnored var clipboardThumbnails: [UUID: NSImage] = [:]
    @ObservationIgnored var copyClipboardItem: (ClipboardHistory.Item) -> Void = { _ in }
    @ObservationIgnored var removeClipboardItem: (ClipboardHistory.Item) -> Void = { _ in }
    @ObservationIgnored var clearClipboardHistory: () -> Void = {}
    @ObservationIgnored var sendClipboardItemToPhone: (ClipboardHistory.Item) -> Void = { _ in }

    func beginTextEntry(_ entry: TextEntry) {
        isExpanded = true
        textEntry = entry
    }

    func endTextEntry() {
        textEntry = nil
    }

    // Mac gardé éveillé : à la main (avec ou sans fin) ou pendant qu'une session Claude Code travaille.
    var keepAwakeLevel: KeepAwake.Level = .off
    var keepAwakeManual = false
    var keepAwakeUntil: Date?
    @ObservationIgnored var setKeepAwake: (TimeInterval?) -> Void = { _ in }
    @ObservationIgnored var stopKeepAwake: () -> Void = {}

    /// Jusqu'à quand la luminosité est pilotée par les touches (la relecture périodique ne doit pas montrer les
    /// niveaux intermédiaires du glissement).
    @ObservationIgnored var brightnessDrivenUntil = Date.distantPast

    // Volume ou luminosité qui vient de changer, affiché sous l'encoche un court instant.
    private(set) var levelHUD: LevelHUD?
    @ObservationIgnored private var levelTask: Task<Void, Never>?

    func showLevel(_ hud: LevelHUD) {
        levelHUD = hud
        levelTask?.cancel()
        levelTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(LevelHUD.duration))
            guard !Task.isCancelled else { return }
            self?.levelHUD = nil
        }
    }

    // Toast affiché en ce moment (géré par post(_:)).
    private(set) var toast: Toast?
    /// Compteur de liserés d'action : chaque incrément déclenche un balayage orange sur le contour de l'île.
    var actionSweep = 0
    @ObservationIgnored private var toastQueue: [Toast] = []
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    /// Envoie une commande au lecteur (branché par le provider Now Playing).
    @ObservationIgnored var sendCommand: (NowPlayingCommand) -> Void = { _ in }
    @ObservationIgnored var seek: (Double) -> Void = { _ in }
    @ObservationIgnored var selectOutput: (AudioDevice) -> Void = { _ in }

    /// Popup ouverte au-dessus de l'île (menu de sortie, fenêtre AirPlay) : l'île reste alors déployée.
    private var popupsOpen = 0
    private var popupStartedAt: Date?
    private var popupEndedAt: Date?
    /// Bouton AirPlay affiché dans l'île : un clic dessus ne doit pas ouvrir ou fermer l'île.
    @ObservationIgnored weak var airPlayButton: NSView?

    func beginPopup() {
        popupsOpen += 1
        popupStartedAt = Date()
        DebugLog.write("popup: début (\(popupsOpen))")
    }

    func endPopup() {
        popupsOpen = max(0, popupsOpen - 1)
        popupEndedAt = Date()
        DebugLog.write("popup: fin (\(popupsOpen))")
    }

    /// Vrai si un clic sur l'île doit être ignoré : il tombe sur le bouton AirPlay (le geste de l'île le voit
    /// avant que la popup ne s'ouvre), une popup est ouverte, ou elle vient de se fermer.
    var ignoresIslandTap: Bool {
        if let b = airPlayButton, let w = b.window {
            let rect = w.convertToScreen(b.convert(b.bounds, to: nil)).insetBy(dx: -6, dy: -6)
            if rect.contains(NSEvent.mouseLocation) { return true }
        }
        let recentlyClosed = popupEndedAt.map { Date().timeIntervalSince($0) < 0.8 } ?? false
        return isPopupOpen || recentlyClosed
    }

    /// Vrai tant qu'une popup est ouverte. Une popup restée « ouverte » plus de 2 minutes est ignorée,
    /// pour qu'une fin manquée ne bloque jamais l'île.
    var isPopupOpen: Bool {
        guard popupsOpen > 0, let start = popupStartedAt else { return false }
        return Date().timeIntervalSince(start) < 120
    }

    var mode: Mode {
        if onboarding != nil || editingGeneral || pendingPermission != nil || shelfTargeted { return .expanded }
        if prompterOn { return .prompter }
        if isExpanded { return .expanded }
        if toast != nil || levelHUD != nil { return .compact }
        if Prefs.callControls, callDevices.showsMutedInCompact { return .compact }
        if Prefs.showMusic, nowPlaying?.isPlaying == true { return .compact }
        return .idle
    }

    /// Sans encoche (écran externe, MacBook fermé), l'île disparaît au repos : elle ne revient qu'au survol
    /// du haut de l'écran ou quand il y a quelque chose à montrer, sauf si l'utilisateur veut la garder.
    var hidesWhenIdle: Bool { !notch.hasNotch && !Prefs.notchlessPillVisible }

    // MARK: Île large en pages

    /// Largeur de l'écran de l'île (pour la largeur de la vue ouverte).
    var screenWidth: CGFloat = 1512
    /// Page choisie ; `pageStep` donne le sens de l'animation (+1 : la nouvelle page arrive de la droite).
    var page: IslandPage = .general(0)

    /// Accueil du premier lancement, affiché dans l'île tant qu'il est en cours.
    var onboarding: OnboardingState?
    var pageStep = 1
    /// Décalage de la page pendant qu'on la fait glisser à deux doigts (0 au repos).
    var pageDrag: CGFloat = 0
    /// Cadre de la colonne de musique dans la fenêtre (origine en haut à gauche) : y glisser change de morceau.
    @ObservationIgnored var musicFrame: CGRect = .zero

    /// Largeurs naturelles des deux côtés de la barre du haut (date et météo ; boutons et batterie), mesurées.
    var statusLeftWidth: CGFloat = 0
    var statusRightWidth: CGFloat = 0

    /// Disposition du Général choisie par l'utilisateur (colonnes, contenu, largeur, page).
    var generalLayout: GeneralLayout = Prefs.generalLayout {
        didSet { if generalLayout != oldValue { Prefs.generalLayout = generalLayout } }
    }
    /// Où vit chaque fonction (île ou tiroir) et ce que le tiroir montre.
    var drawerSetup: DrawerSetup = Prefs.drawerSetup {
        didSet { if drawerSetup != oldValue { Prefs.drawerSetup = drawerSetup } }
    }
    /// Mode édition du Général (crayon) : l'île reste ouverte et montre l'éditeur.
    var editingGeneral = false {
        didSet { if editingGeneral { isExpanded = true } }
    }

    // MARK: Blocs de l'île ouverte

    // MARK: Toasts

    func post(_ toast: Toast) {
        toastQueue.append(toast)
        if self.toast == nil { showNextToast() }
    }

    private func showNextToast() {
        guard !toastQueue.isEmpty else {
            toast = nil
            return
        }
        toast = toastQueue.removeFirst()
        if case .agent(.attention)? = toast?.kind { actionSweep &+= 1 }
        if Prefs.haptics { Haptics.tap() }
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            self?.showNextToast()
        }
    }
}

enum Layout {
    static let compactWing: CGFloat = 76
    static let expandedWidth: CGFloat = 520
    /// « Rien en lecture », affiché seulement quand aucun bloc n'est visible.
    static let musicPlaceholder: CGFloat = 62
    static let lyricLine: CGFloat = 26
    static let compactLyricsWidth: CGFloat = 420
    static let agentLine: CGFloat = 34
    static let permissionCard: CGFloat = 66
    /// Plan de Claude Code : en-tête, texte à faire défiler, boutons.
    static let planCard: CGFloat = 330
    static let planFeedback: CGFloat = 38
    /// Carte de question : en-tête (agent, question), une ligne par choix, puis les boutons.
    static let questionHeader: CGFloat = 58
    static let questionOption: CGFloat = 34
    static let questionFooter: CGFloat = 30
    static let quickAddRow: CGFloat = 52
    static let clipboardRow: CGFloat = 36
    /// Recherche et sept lignes d'historique.
    static let clipboardPanel: CGFloat = 300
    /// Barre de niveau (volume, luminosité) sous l'encoche.
    static let levelBar: CGFloat = 16
    static let cameraPreview: CGFloat = 150
    static let prompterWidth: CGFloat = 560
    /// Texte et commandes du prompteur, sous l'encoche.
    static let prompterHeight: CGFloat = 156
    static let topFlare: CGFloat = 10
    /// Île large : marges intérieures, hauteur de la page Général, rangée des points.
    static let wideInset: CGFloat = 26
    /// Marge des deux côtés de l'encoche (date à gauche, boutons à droite), plus près du bord.
    static let wingInset: CGFloat = 18
    static let wideTop: CGFloat = 10
    static let wideBottom: CGFloat = 12
    static let pageDots: CGFloat = 20
    /// Demande de Claude en haut du Général : autorisation sur une ligne, ou question et ses choix côte à côte.
    static let inlinePermission: CGFloat = 50
    static let inlineQuestion: CGFloat = 86
    /// Bande de dépôt en haut de l'île pendant qu'un fichier la survole.
    static let dropZone: CGFloat = 52
    /// Accueil : une page simple, ou la grille des fonctions.
    static let onboardingPage: CGFloat = 112
    static let onboardingFeatures: CGFloat = 150
    /// Éditeur du Général dans l'île : en-tête, cartes, réglages de la colonne choisie.
    static let generalEditor: CGFloat = 160
    static let widePlan: CGFloat = 250
    /// Taille fixe de la fenêtre transparente qui héberge l'île.
    static let panelSize = CGSize(width: 1100, height: 720)
}

struct NotchMetrics: Equatable {
    var width: CGFloat
    var height: CGFloat
    var hasNotch: Bool

    static let fallback = NotchMetrics(width: 200, height: 32, hasNotch: false)

    /// Lit la géométrie réelle de l'encoche ; sans encoche, simule une petite pilule.
    static func of(_ screen: NSScreen) -> NotchMetrics {
        let top = screen.safeAreaInsets.top
        // `defaults write io.github.phhrt.phare simulateNoNotch -bool YES` : teste le mode sans encoche sur un MacBook.
        if top > 0, !UserDefaults.standard.bool(forKey: "simulateNoNotch"), let left = screen.auxiliaryTopLeftArea,
            let right = screen.auxiliaryTopRightArea
        {
            let width = screen.frame.width - left.width - right.width
            return NotchMetrics(width: width, height: top, hasNotch: true)
        }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return NotchMetrics(width: 190, height: max(menuBar, 24), hasNotch: false)
    }
}

struct Toast: Equatable, Identifiable {
    enum Kind: Equatable {
        case power(pluggedIn: Bool, percent: Int)
        case lowBattery(percent: Int)
        case audioDevice(name: String, symbol: String, battery: HeadphoneBattery?)
        case portal(name: String, symbol: String)
        case agent(AgentEvent)
        case meeting(minutes: Int)
        case claudeUsage(percent: Int)
        /// Envoi mis en attente pour l'iPhone (nombre d'envois en attente).
        case portalOutgoing(waiting: Int)
        /// L'iPhone a récupéré tous les envois.
        case portalDelivered
        /// Tâche ajoutée dans l'Inbox, ou échec.
        case taskAdded
        case taskFailed
        /// Élément de l'historique recopié.
        case copied
        /// Roue de conversion : en cours, terminée (nombre de fichiers créés), échec.
        case converting
        case converted(count: Int)
        case convertFailed
        case updateAvailable(version: String)
    }
    let id = UUID()
    let kind: Kind
}

enum Haptics {
    static func tap() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }
}
