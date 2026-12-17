import Foundation

/// Un petit secret dans un fichier lisible par l'utilisateur seul : dossier 0700, fichier 0600, écriture atomique.
/// Remplace le trousseau « ancien » de macOS, qui redemande l'accès à chaque nouvelle version de l'app.
/// Un fichier aux droits trop ouverts, ou qui n'appartient pas à l'utilisateur, est ignoré (lu comme absent).
public struct ProtectedFile: Sendable {
    public let url: URL

    public init(_ url: URL) { self.url = url }

    /// Le contenu (sans blancs autour), ou nil : absent, vide, droits trop ouverts ou autre propriétaire.
    public func read() -> String? {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
            let mode = (attrs[.posixPermissions] as? NSNumber)?.intValue,
            let owner = (attrs[.ownerAccountID] as? NSNumber)?.uint32Value,
            mode & 0o077 == 0, owner == getuid(),
            let data = fm.contents(atPath: url.path),
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else { return nil }
        return text
    }

    /// Écrit `text` d'un coup (fichier temporaire puis remplacement) ; false si l'écriture échoue.
    @discardableResult
    public func write(_ text: String) -> Bool {
        let fm = FileManager.default
        let directory = url.deletingLastPathComponent()
        do {
            try fm.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            let temp = directory.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
            guard fm.createFile(atPath: temp.path, contents: Data(text.utf8), attributes: [.posixPermissions: 0o600])
            else { return false }
            if fm.fileExists(atPath: url.path) {
                _ = try fm.replaceItemAt(url, withItemAt: temp)
            } else {
                try fm.moveItem(at: temp, to: url)
            }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            return false
        }
    }

    public func delete() {
        try? FileManager.default.removeItem(at: url)
    }
}
