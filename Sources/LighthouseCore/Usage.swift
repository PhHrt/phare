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

    /// Envoyer seulement si l'app est appairée et que Portal a annoncé la capacité (un vieux Portal : rien).
    public static func shouldSend(server: LHServerState?, paired: Bool) -> Bool {
        paired && server?.supports(capability) == true
    }
}
