import Foundation
import LighthouseCore

/// Ce que l'appairage a donné.
public enum PairOutcome: Equatable, Sendable {
    case paired
    /// Portal a refusé le code (faux, expiré, déjà utilisé) ; `message` est le sien, s'il en donne un.
    case refused(message: String?)
    case unreachable
    /// Portal a répondu sans jeton, ou le fichier du jeton n'a pas pu être écrit.
    case failed
}

/// Refuse toute redirection : une réponse de Portal ne peut pas envoyer Lighthouse ailleurs que sur la boucle locale.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Le client de l'API locale de Portal. Il ne parle qu'à `127.0.0.1:8765` (`LHEndpoint`) ; le jeton est lu dans
/// son fichier protégé ici, hors du fil principal, et ne sort jamais de l'en-tête `LHEndpoint.tokenHeader`. Deux GET, l'échange
/// du code d'appairage, et les gestes des habitudes (`POST /api/lh/geste`, que Portal journalise et sait annuler).
public actor PortalClient {
    private let session: URLSession
    private let tokens: any TokenStore
    private let redirects = NoRedirects()

    public init(tokens: any TokenStore = FileTokenStore()) {
        self.tokens = tokens
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 5
        // Plafond large : un geste sur une tâche attend que Portal l'écrive dans Rappels (jusqu'à 40 s côté Portal).
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.connectionProxyDictionary = [:]
        session = URLSession(configuration: config, delegate: redirects, delegateQueue: nil)
    }

    public func hasToken() -> Bool { tokens.read() != nil }

    public func forget() { tokens.delete() }

    /// `GET /api/lh/tiroir`, avec `If-None-Match` si on a déjà une photo. Nil : pas de jeton (pas appairé).
    public func fetchDrawer(ifNoneMatch etag: String?) async -> FetchOutcome? {
        guard let token = tokens.read() else { return nil }
        guard let (status, data, headers) = await send(path: "/api/lh/tiroir", token: token, etag: etag) else {
            return .unreachable
        }
        switch status {
        case 200: return .fresh(data, etag: headers["etag"])
        case 304: return .notModified
        case 401, 403: return .unauthorized
        default: return .serverError(status)
        }
    }

    /// `GET /api/lh/etat` : versions servies et pages. Nil si on ne peut pas le lire (le tiroir s'en passe).
    public func fetchState() async -> LHServerState? {
        guard let token = tokens.read(),
            let (status, data, _) = await send(path: "/api/lh/etat", token: token, etag: nil),
            status == 200
        else { return nil }
        return try? LHServerState.decode(data)
    }

    /// `POST /api/lh/geste` : un geste sur une proposition, une habitude ou une tâche. 200 : fait ; 409 : créneau pris,
    /// avec les propositions à jour ; 400 : un message lisible ; 401 : le jeton n'est plus accepté. Délai de 45 s : Portal
    /// attend jusqu'à 40 s que la tâche de fond écrive dans Rappels ; abandonner avant ferait croire à un échec.
    public func perform(_ gesture: LHGestureRequest) async -> LHGestureResult {
        guard let token = tokens.read() else { return .unauthorized }
        guard let body = gesture.body(),
            let (status, data, _) = await send(
                path: "/api/lh/geste", token: token, etag: nil, method: "POST", body: body, timeout: 45)
        else { return .unreachable }
        return LHGestureResult.parse(status: status, data: data)
    }

    /// `POST /api/lh/usage` : un nombre à compter, rien d'autre. Sans attente ni nouvelle tentative ; toute erreur est ignorée.
    public func reportUsage(_ event: LHUsageEvent) async {
        guard let token = tokens.read(), let body = event.body() else { return }
        _ = await send(path: "/api/lh/usage", token: token, etag: nil, method: "POST", body: body, timeout: 3)
    }

    /// `POST /api/lh/appairer` : échange le code à 8 caractères contre le jeton, qui va dans son fichier protégé.
    public func pair(code: String) async -> PairOutcome {
        guard let normalized = PairingCode.normalize(code) else { return .refused(message: nil) }
        let body = try? JSONSerialization.data(withJSONObject: ["code": normalized])
        guard
            let (status, data, _) = await send(
                path: "/api/lh/appairer", token: nil, etag: nil, method: "POST", body: body)
        else { return .unreachable }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200 else {
            let message = (json?["message"] as? String) ?? (json?["erreur"] as? String)
            return .refused(message: message)
        }
        guard let token = (json?["jeton"] as? String) ?? (json?["token"] as? String), !token.isEmpty,
            tokens.save(token)
        else { return .failed }
        return .paired
    }

    // MARK: Transport

    private func send(
        path: String, token: String?, etag: String?, method: String = "GET", body: Data? = nil,
        timeout: TimeInterval? = nil
    ) async -> (Int, Data, [String: String])? {
        guard let url = LHEndpoint.url(path: path), LHEndpoint.isAllowed(url) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let timeout { request.timeoutInterval = timeout }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue(token, forHTTPHeaderField: LHEndpoint.tokenHeader) }
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, let final = http.url, LHEndpoint.isAllowed(final) else {
                return nil
            }
            var headers: [String: String] = [:]
            for (k, v) in http.allHeaderFields { headers["\(k)".lowercased()] = "\(v)" }
            return (http.statusCode, data, headers)
        } catch {
            return nil
        }
    }
}
