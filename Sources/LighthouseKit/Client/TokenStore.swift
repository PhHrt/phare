import Foundation
import Security

/// Où vit le jeton de Portal. Le jeton n'est ni dans un fichier, ni dans les préférences, ni dans une URL.
public protocol TokenStore: Sendable {
    func read() -> String?
    func save(_ token: String) -> Bool
    func delete()
}

/// Le trousseau de l'utilisateur : un mot de passe générique, propre à cette app et à ce Mac.
public struct KeychainTokenStore: TokenStore {
    public static let service = "io.github.phhrt.lighthouse"
    public static let account = "portal-token"

    public init() {}

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
        ]
    }

    public func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ token: String) -> Bool {
        delete()
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    public func delete() {
        SecItemDelete(query as CFDictionary)
    }
}
