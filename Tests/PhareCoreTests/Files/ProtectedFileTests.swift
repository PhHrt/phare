import Foundation
import Testing

@testable import PhareCore

struct ProtectedFileTests {
    func tempFile() -> ProtectedFile {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "protected-\(UUID().uuidString)/sous-dossier", isDirectory: true)
        return ProtectedFile(dir.appendingPathComponent("cle"))
    }

    func mode(_ path: String) -> Int {
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        return ((attrs?[.posixPermissions] as? NSNumber)?.intValue ?? -1) & 0o777
    }

    @Test func writesWithPrivatePermissionsAndReadsBack() {
        let f = tempFile()
        #expect(f.read() == nil)
        #expect(f.write("secret\n"))
        #expect(f.read() == "secret")
        #expect(mode(f.url.path) == 0o600)
        #expect(mode(f.url.deletingLastPathComponent().path) == 0o700)
    }

    @Test func overwritesAtomically() {
        let f = tempFile()
        #expect(f.write("un"))
        #expect(f.write("deux"))
        #expect(f.read() == "deux")
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: f.url.deletingLastPathComponent().path))
        #expect(leftovers == ["cle"])
    }

    @Test func ignoresFileReadableByOthers() throws {
        let f = tempFile()
        #expect(f.write("secret"))
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: f.url.path)
        #expect(f.read() == nil)
    }

    @Test func emptyFileAndDeleteReadAsAbsent() {
        let f = tempFile()
        #expect(f.write("  "))
        #expect(f.read() == nil)
        #expect(f.write("secret"))
        f.delete()
        #expect(f.read() == nil)
    }
}
