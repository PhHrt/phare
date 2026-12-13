import PhareCore
import SwiftUI

/// Journal de debug dans ~/Library/Logs/Phare.log (activé seulement si ISLAND_DEBUG=1 ou le fichier existe déjà).
enum DebugLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Phare.log")

    static func write(_ message: String) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let line = "\(Date().formatted(.iso8601)) \(message)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        }
    }
}
