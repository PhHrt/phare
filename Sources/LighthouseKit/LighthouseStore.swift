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
    @ObservationIgnored private let client: PortalClient
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults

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
            return
        }
        guard await client.hasToken() else {
            feed.setPaired(false)
            return
        }
        feed.setPaired(true)
        if feed.server == nil, let state = await client.fetchState() { feed.apply(server: state) }
        guard let outcome = await client.fetchDrawer(ifNoneMatch: feed.ifNoneMatch), !Task.isCancelled else { return }
        feed.apply(outcome, now: Date())
    }

    // MARK: Appairage

    /// Lit le trousseau (hors du fil principal) pour savoir si Lighthouse est appairé, sans toucher au réseau.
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

    /// « Oublier » : le jeton quitte le trousseau, la photo quitte la mémoire.
    public func forget() async {
        await client.forget()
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
