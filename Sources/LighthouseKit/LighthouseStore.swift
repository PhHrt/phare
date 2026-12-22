import Foundation
import LighthouseCore
import Observation

/// L'état de Lighthouse en mémoire : la dernière photo de Portal et où en est la connexion. Rien n'est écrit sur
/// le disque. Les pages le lisent ; le tiroir le rafraîchit à son ouverture, puis chaque minute tant qu'il est
/// ouvert ; fermé, il ne fait ni requête ni minuterie.
@MainActor
@Observable
public final class LighthouseStore {
    public static let refreshInterval: Duration = .seconds(60)
    public static let discreetKey = "lighthouse.discreetMode"

    public private(set) var feed = FeedState(paired: true)
    /// Le message du dernier geste, et le ↶ qui le défait ; il s'efface seul (30 s avec ↶, 5 s sans).
    public private(set) var feedback: LHFeedback?
    /// Tâches cochées à l'instant : leur rond est rempli avant la confirmation de Portal, jusqu'au rafraîchissement.
    public private(set) var completing: Set<String> = []
    /// Groupes de tâches de mails dépliés dans Courrier (clés de `LHMailGroup`) : en mémoire, jamais sur le disque.
    public private(set) var expandedMailGroups: Set<String> = []
    /// Le bandeau de Courrier déplié (un seul à la fois) : en mémoire seulement.
    public private(set) var openBanner: LHMailBanner?
    /// Position du groupe de doublons montré (un seul à la fois) ; 0 au lancement.
    public private(set) var duplicatesIndex = 0
    /// Groupes de doublons dont un geste attend la réponse de Portal (boutons désactivés, indicateur).
    public private(set) var busyDuplicates: Set<String> = []
    /// Position de l'élément des mails envoyés montré ; 0 au lancement.
    public private(set) var sentIndex = 0
    /// Éléments des mails envoyés dont un geste attend la réponse de Portal.
    public private(set) var busySent: Set<String> = []
    @ObservationIgnored private let client: PortalClient
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var feedbackTimer: Task<Void, Never>?
    @ObservationIgnored private var sending = false
    /// Tâches dont un geste attend la réponse de Portal.
    @ObservationIgnored private var tasksInFlight: Set<String> = []
    /// Usage signalé avant que l'état de Portal soit connu (première ouverture après le lancement).
    @ObservationIgnored private var pendingUsage: [LHUsageEvent] = []
    /// Relire l'état de Portal (capacités) à la prochaine demande : à chaque ouverture du tiroir, pour suivre une mise
    /// à jour de Portal sans relancer l'app.
    @ObservationIgnored private var stateStale = true

    public init(client: PortalClient = PortalClient(), defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
    }

    /// Mode discret : les titres sensibles (tâches tirées des mails) sont masqués.
    public var discreet: Bool {
        get {
            access(keyPath: \.discreet)
            return defaults.bool(forKey: Self.discreetKey)
        }
        set {
            withMutation(keyPath: \.discreet) { defaults.set(newValue, forKey: Self.discreetKey) }
        }
    }

    public var privacy: LHPrivacy { LHPrivacy(maskReason: discreet ? .discreetMode : nil) }

    // MARK: Tiroir ouvert / fermé

    /// Le tiroir s'ouvre : une demande tout de suite (avec `If-None-Match`), puis une par minute.
    public func drawerDidOpen() {
        guard loop == nil else { return }
        stateStale = true
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }

    /// Le tiroir se ferme : plus aucune minuterie, la requête en cours est abandonnée.
    public func drawerDidClose() {
        loop?.cancel()
        loop = nil
    }

    // MARK: Rafraîchir

    public func refresh() async {
        if let demo = Self.demoSnapshot() {
            feed.setPaired(true)
            feed.apply(snapshot: demo, etag: nil, now: Date())
            clampBanners()
            return
        }
        guard await client.hasToken() else {
            feed.setPaired(false)
            return
        }
        feed.setPaired(true)
        if feed.server == nil || stateStale, let state = await client.fetchState() {
            stateStale = false
            feed.apply(server: state)
            flushPendingUsage()
        }
        guard let outcome = await client.fetchDrawer(ifNoneMatch: feed.ifNoneMatch), !Task.isCancelled else { return }
        feed.apply(outcome, now: Date())
        clampBanners()
    }

    /// L'élément suivant prend la place d'un élément disparu : même position, bornée à la nouvelle taille.
    private func clampBanners() {
        duplicatesIndex = Self.clamp(duplicatesIndex, count: feed.snapshot?.duplicates.count ?? 0)
        sentIndex = Self.clamp(sentIndex, count: feed.snapshot?.sent.count ?? 0)
    }

    // MARK: Usage

    /// Signale à Portal une ouverture ou une page vue (des nombres), si Portal l'annonce et que l'app est appairée.
    /// Avant que l'état de Portal soit connu, l'événement attend (20 au plus) ; ensuite, sans file ni nouvelle tentative.
    public func reportUsage(_ event: LHUsageEvent) {
        switch LHUsageEvent.decide(server: feed.server, paired: isPaired) {
        case .send: send(event)
        case .hold: pendingUsage = Array((pendingUsage + [event]).suffix(LHUsageEvent.maxPending))
        case .drop: break
        }
    }

    /// L'état de Portal vient d'arriver : les événements en attente partent s'il sait compter, sinon ils sont oubliés.
    private func flushPendingUsage() {
        let pending = pendingUsage
        pendingUsage = []
        guard LHUsageEvent.decide(server: feed.server, paired: isPaired) == .send else { return }
        pending.forEach(send)
    }

    private func send(_ event: LHUsageEvent) {
        let client = client
        Task { await client.reportUsage(event) }
    }

    // MARK: Gestes

    /// Portal sait recevoir des gestes et répond : sinon les cartes n'affichent aucun bouton d'écriture.
    public var canAct: Bool { feed.server?.supports("gestes") == true && feed.status == .live }

    /// Portal sait cocher et reporter des tâches (capacité « taches ») : sinon, ni rond ni menu sur les lignes.
    public var canActOnTasks: Bool { feed.server?.supports("taches") == true && feed.status == .live }

    /// Portal sait regrouper les doublons (capacité « doublons ») : sinon, pas de bandeau.
    public var canActOnDuplicates: Bool { feed.server?.supports("doublons") == true && feed.status == .live }

    /// Groupe précédent (−1) ou suivant (+1), borné aux groupes de la photo.
    public func moveDuplicate(by step: Int) {
        duplicatesIndex = Self.clamp(duplicatesIndex + step, count: feed.snapshot?.duplicates.count ?? 0)
    }

    /// Portal lit les mails envoyés (capacité « envoyes ») : sinon, pas de bandeau.
    public var canActOnSent: Bool { feed.server?.supports("envoyes") == true && feed.status == .live }

    /// Élément précédent (−1) ou suivant (+1) des mails envoyés.
    public func moveSent(by step: Int) {
        sentIndex = Self.clamp(sentIndex + step, count: feed.snapshot?.sent.count ?? 0)
    }

    private static func clamp(_ index: Int, count: Int) -> Int { min(max(index, 0), max(count - 1, 0)) }

    /// Déplie ou replie un bandeau de Courrier ; l'ouvrir replie l'autre.
    public func toggleBanner(_ banner: LHMailBanner) { openBanner = LHMailBanner.toggled(openBanner, tap: banner) }

    /// Déplie ou replie un groupe de tâches de mails.
    public func toggleMailGroup(_ key: String) {
        if expandedMailGroups.contains(key) { expandedMailGroups.remove(key) } else { expandedMailGroups.insert(key) }
    }

    /// Envoie un geste, montre ce que Portal en dit (avec ↶ s'il est annulable), puis relit le tiroir. Un seul geste
    /// à la fois : un second clic pendant l'envoi est ignoré.
    public func perform(_ gesture: LHGestureRequest) async {
        guard canAct || canActOnTasks || canActOnDuplicates || canActOnSent else { return }
        // Un groupe de doublons : un seul geste à la fois par groupe, boutons désactivés pendant l'envoi.
        let group = gesture.gesture == "annuler" ? nil : gesture.groupID
        if let group {
            guard !busyDuplicates.contains(group) else { return }
            busyDuplicates.insert(group)
        }
        defer { if let group { busyDuplicates.remove(group) } }
        // Pareil pour un élément des mails envoyés (un geste peut prendre 5 à 10 s).
        let send = gesture.gesture == "annuler" ? nil : gesture.sendID
        if let send {
            guard !busySent.contains(send) else { return }
            busySent.insert(send)
        }
        defer { if let send { busySent.remove(send) } }
        // Les gestes sur des tâches différentes partent en même temps (Portal les écrit d'un seul passage) : on ne
        // bloque que le même geste en double sur la même tâche. Les autres gestes restent un à la fois.
        if let task = gesture.taskID, gesture.gesture != "annuler" {
            guard !tasksInFlight.contains(task) else { return }
            tasksInFlight.insert(task)
        } else {
            guard !sending else { return }
            sending = true
        }
        defer {
            if let task = gesture.taskID, gesture.gesture != "annuler" {
                tasksInFlight.remove(task)
            } else {
                sending = false
            }
        }
        // Cocher, reporter, « pas pertinent » : la ligne réagit tout de suite (rond plein) ; elle disparaît au
        // rafraîchissement qui suit la réponse de Portal.
        let ticked = gesture.gesture == "annuler" ? nil : gesture.taskID
        if let ticked { completing.insert(ticked) }
        defer { if let ticked { completing.remove(ticked) } }
        switch await client.perform(gesture) {
        case .done(let reply):
            show(LHFeedback(message: reply.message, undoID: reply.isUndoable ? reply.undoID : nil))
            // Un échec (`ok: false`) montre le message sans rien retirer : pas de relecture.
            if reply.isOK { await refresh() }
        case .conflict(let message, let proposals):
            feed.replaceProposals(proposals)
            show(LHFeedback(message: message))
            await refresh()
        case .rejected(let message):
            show(LHFeedback(message: message))
        case .unauthorized:
            feed.apply(.unauthorized, now: Date())
        case .unreachable:
            show(LHFeedback(message: String(localized: "Portal ne répond pas.")))
        }
    }

    private func show(_ new: LHFeedback) {
        feedbackTimer?.cancel()
        feedback = new
        feedbackTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(new.lifetime))
            guard !Task.isCancelled else { return }
            self?.feedback = nil
        }
    }

    // MARK: Appairage

    /// Lit le jeton (hors du fil principal) pour savoir si Lighthouse est appairé, sans toucher au réseau.
    public func syncPairing() async {
        feed.setPaired(await client.hasToken())
    }

    public func pair(code: String) async -> PairOutcome {
        let outcome = await client.pair(code: code)
        if outcome == .paired {
            feed.setPaired(true)
            await refresh()
        }
        return outcome
    }

    /// « Oublier » : le jeton est effacé, la photo quitte la mémoire.
    public func forget() async {
        await client.forget()
        feedbackTimer?.cancel()
        feedback = nil
        feed.setPaired(false)
    }

    public var isPaired: Bool { feed.status != .notPaired }

    // MARK: Données de test

    /// Pour les captures d'écran : avec `debugCommands` actif et `lighthouseDemoFile` pointant vers une fixture du
    /// contrat, le tiroir montre cette photo, avancée à l'heure d'aujourd'hui. Aucun réseau.
    private static func demoSnapshot() -> LHSnapshot? {
        let d = UserDefaults.standard
        guard d.bool(forKey: "debugCommands"), let path = d.string(forKey: "lighthouseDemoFile"),
            let data = FileManager.default.contents(atPath: path), let snapshot = try? LHSnapshot.decode(data),
            let generated = snapshot.generatedAt
        else { return nil }
        return snapshot.shifted(by: Date().timeIntervalSince(generated))
    }
}
