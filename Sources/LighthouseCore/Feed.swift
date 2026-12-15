import Foundation

/// Ce qu'une demande à Portal a donné.
public enum FetchOutcome: Equatable, Sendable {
    case fresh(Data, etag: String?)
    case notModified
    /// 401 ou 403 : le jeton n'est pas (ou plus) accepté.
    case unauthorized
    /// Pas de réponse (Portal éteint, boucle locale fermée, délai dépassé).
    case unreachable
    case serverError(Int)
    /// Une réponse qui n'est pas un objet JSON lisible.
    case unreadable
}

/// Où en est la connexion à Portal, pour les pages.
public enum FeedStatus: Equatable, Sendable {
    /// Aucun jeton dans le trousseau : Lighthouse n'est pas appairé.
    case notPaired
    /// Jeton refusé : à refaire (révoqué ou expiré).
    case unauthorized
    /// Pas encore de réponse.
    case loading
    /// Portal a répondu à la dernière demande.
    case live
    /// Portal ne répond plus ; on montre la dernière photo, datée de `lastSeen`.
    case offline(lastSeen: Date)
    /// Portal ne répond pas et on n'a jamais rien reçu.
    case unreachable
    /// Portal ne sert plus la version du contrat qu'on comprend.
    case incompatible
}

/// L'état du rafraîchissement : dernière photo, ETag, résultat de la dernière demande. Pur : on lui donne les
/// résultats, il dit quoi afficher. La photo reste en mémoire, nulle part ailleurs.
public struct FeedState: Equatable, Sendable {
    public private(set) var snapshot: LHSnapshot?
    public private(set) var etag: String?
    /// Dernière fois que Portal a répondu (200 ou 304).
    public private(set) var lastSeen: Date?
    public private(set) var status: FeedStatus
    public private(set) var server: LHServerState?

    public init(paired: Bool) {
        status = paired ? .loading : .notPaired
    }

    /// L'en-tête `If-None-Match` à envoyer : l'ETag de la photo gardée, s'il y en a une.
    public var ifNoneMatch: String? { snapshot == nil ? nil : etag }

    public mutating func setPaired(_ paired: Bool) {
        guard paired else {
            self = FeedState(paired: false)
            return
        }
        if status == .notPaired || status == .unauthorized { status = snapshot == nil ? .loading : .live }
    }

    public mutating func apply(_ outcome: FetchOutcome, now: Date) {
        switch outcome {
        case .fresh(let data, let newTag):
            guard let decoded = try? LHSnapshot.decode(data) else {
                markFailure(now: now)
                return
            }
            apply(snapshot: decoded, etag: newTag, now: now)
        case .notModified:
            // Sans photo, un 304 n'a pas de sens (on n'a pas envoyé d'ETag) : on le traite comme une panne.
            guard snapshot != nil else {
                markFailure(now: now)
                return
            }
            markSeen(now)
        case .unauthorized:
            status = .unauthorized
        case .unreachable, .serverError, .unreadable:
            markFailure(now: now)
        }
    }

    /// Une photo déjà lue (données de test, ou réponse décodée).
    public mutating func apply(snapshot: LHSnapshot, etag: String?, now: Date) {
        self.snapshot = snapshot
        self.etag = etag
        markSeen(now)
    }

    public mutating func apply(server: LHServerState) {
        self.server = server
        if !server.servesSupportedVersion { status = .incompatible }
    }

    /// Un geste a échoué parce que le créneau était pris : Portal joint les propositions à jour, qu'on montre tout
    /// de suite sans attendre la prochaine lecture.
    public mutating func replaceProposals(_ proposals: [LHProposal]) {
        snapshot?.toCast = proposals
    }

    private mutating func markSeen(_ now: Date) {
        lastSeen = now
        status = server.map { $0.servesSupportedVersion } == false ? .incompatible : .live
    }

    private mutating func markFailure(now: Date) {
        if status == .incompatible { return }
        status = lastSeen.map { .offline(lastSeen: $0) } ?? .unreachable
    }

    /// La page demandée est servie par Portal (selon `/api/lh/etat` quand on l'a lu).
    public func serves(page: String) -> Bool { server?.serves(page: page) ?? true }
}
