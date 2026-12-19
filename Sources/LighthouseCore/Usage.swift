import Foundation

/// Ce que Lighthouse signale à Portal de l'usage du tiroir : des nombres, jamais de contenu.
/// `POST /api/lh/usage`, corps `{"evenement": "ouverture"}` ou `{"evenement": "page", "page": "<id>"}`.
public enum LHUsageEvent: Equatable, Sendable {
    case opened
    case page(String)

    /// Les seules pages que Portal accepte (400 sinon) : liste fermée, des deux côtés.
    public static let allowedPages: Set<String> = [
        "overview", "calendrier", "a_caser", "echeances", "courrier", "agents", "library",
    ]
    /// Capacité annoncée par `GET /api/lh/etat` quand Portal sait compter.
    public static let capability = "usage"

    /// Une page vue. Nil si l'id n'est pas dans la liste fermée : rien ne part.
    public static func pageShown(_ id: String) -> LHUsageEvent? {
        allowedPages.contains(id) ? .page(id) : nil
    }

    /// Le corps JSON à envoyer.
    public func body() -> Data? {
        let object: [String: String]
        switch self {
        case .opened: object = ["evenement": "ouverture"]
        case .page(let id):
            guard Self.allowedPages.contains(id) else { return nil }
            object = ["evenement": "page", "page": id]
        }
        return try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    /// Que faire d'un événement : l'envoyer (appairée, et Portal a annoncé la capacité), le garder le temps que l'état de Portal arrive (première ouverture après
    /// le lancement), ou le jeter (pas appairé, ou Portal ne sait pas compter).
    public enum Decision: Equatable, Sendable { case send, hold, drop }

    public static func decide(server: LHServerState?, paired: Bool) -> Decision {
        guard paired else { return .drop }
        guard let server else { return .hold }
        return server.supports(capability) ? .send : .drop
    }

    /// Événements gardés au plus en attendant l'état de Portal : au-delà, les plus anciens sont oubliés.
    public static let maxPending = 20
}
