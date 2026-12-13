import Foundation

/// L'adresse de l'API de Portal : la boucle locale, rien d'autre (spec § 5.5). Tout ce qui sort de l'app passe
/// par `url(path:)` ; une autre adresse est refusée avant la moindre connexion.
public enum LHEndpoint {
    public static let host = "127.0.0.1"
    public static let port = 8765
    /// En-tête qui porte le jeton, celui que Portal lit pour toutes ses apps (`web.py`, `X-Portal-Jeton`).
    public static let tokenHeader = "X-Portal-Jeton"

    /// L'URL d'un chemin de l'API (`/api/lh/tiroir`). Nil si le chemin n'est pas un chemin de l'API.
    public static func url(path: String) -> URL? {
        guard path.hasPrefix("/api/"), !path.contains("?"), !path.contains("#"), !path.contains("..") else {
            return nil
        }
        return URL(string: "http://\(host):\(port)\(path)")
    }

    /// Vrai pour une URL de la boucle locale sur le bon port, en `http` : ni autre hôte, ni nom, ni identifiants dans l'URL.
    public static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme == "http", url.host == host, url.port == port, url.user == nil, url.password == nil
        else { return false }
        return true
    }
}

/// Le code d'appairage affiché par l'admin de Portal : 8 caractères, valable quelques minutes.
public enum PairingCode {
    public static let length = 8

    /// Majuscules, sans espace ni tiret (un code se recopie souvent par groupes de quatre). Nil s'il ne fait
    /// pas 8 lettres ou chiffres.
    public static func normalize(_ input: String) -> String? {
        let cleaned = input.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard cleaned.count == length, cleaned.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            return nil
        }
        return cleaned
    }
}
