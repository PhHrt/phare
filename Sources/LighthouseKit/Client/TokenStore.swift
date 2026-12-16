import Foundation
import Security

/// Où vit le jeton de Portal. Jamais dans les préférences ni dans une URL.
public protocol TokenStore: Sendable {
    func read() -> String?
    func save(_ token: String) -> Bool
    func delete()
}

/// Un fichier lisible par l'utilisateur seul (dossier 0700, fichier 0600), comme les jetons de Portal
/// (`~/.portal/…/jeton`). Choisi à la place du trousseau le 2026-12-16 : le trousseau redemandait le mot de passe de
/// session à chaque nouvelle version de l'app. Le jeton ne donne accès qu'à l'API locale de Portal (127.0.0.1).
/// Un fichier dont les droits sont trop ouverts, ou qui n'appartient pas à l'utilisateur, est ignoré.
public struct FileTokenStore: TokenStore {
    public static let fileName = "jeton"

    private let directory: URL
    private let legacy: (any TokenStore)?

    /// `legacy` : l'ancien stockage (le trousseau), relu une seule fois pour reprendre un appairage existant, puis vidé.
    public init(directory: URL = FileTokenStore.defaultDirectory, legacy: (any TokenStore)? = KeychainTokenStore()) {
        self.directory = directory
        self.legacy = legacy
    }

    public static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(
            Bundle.main.bundleIdentifier ?? KeychainTokenStore.service, isDirectory: true)
    }

    private var file: URL { directory.appendingPathComponent(Self.fileName) }

    public func read() -> String? {
        if let token = readFile() { return token }
        // Reprise d'un appairage fait avant le 2026-12-16 : le jeton quitte le trousseau pour le fichier.
        guard let legacy, let token = legacy.read() else { return nil }
        if save(token) { legacy.delete() }
        return token
    }

    public func save(_ token: String) -> Bool {
        let fm = FileManager.default
        do {
            try fm.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            let temp = directory.appendingPathComponent(".\(Self.fileName).\(UUID().uuidString)")
            guard fm.createFile(atPath: temp.path, contents: Data(token.utf8), attributes: [.posixPermissions: 0o600])
            else { return false }
            if fm.fileExists(atPath: file.path) {
                _ = try fm.replaceItemAt(file, withItemAt: temp)
            } else {
                try fm.moveItem(at: temp, to: file)
            }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch {
            return false
        }
    }

    /// « Oublier » : le fichier disparaît, et l'ancien trousseau aussi s'il restait quelque chose.
    public func delete() {
        try? FileManager.default.removeItem(at: file)
        legacy?.delete()
    }

    private func readFile() -> String? {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: file.path),
            let mode = (attrs[.posixPermissions] as? NSNumber)?.intValue,
            let owner = (attrs[.ownerAccountID] as? NSNumber)?.uint32Value,
            mode & 0o077 == 0, owner == getuid(),
            let data = fm.contents(atPath: file.path),
            let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !token.isEmpty
        else { return nil }
        return token
    }
}

/// Le trousseau de l'utilisateur : n'est plus que l'ancien stockage, relu une fois pour la reprise (voir `FileTokenStore`).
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
