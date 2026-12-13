import Foundation

@testable import LighthouseCore

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = try requireValue(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    static func snapshot(_ name: String = "tiroir") throws -> LHSnapshot {
        try LHSnapshot.decode(data(name))
    }
}

struct MissingFixture: Error {}

private func requireValue<T>(_ value: T?) throws -> T {
    guard let value else { throw MissingFixture() }
    return value
}

enum Clock {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        c.locale = Locale(identifier: "fr_FR")
        return c
    }()
    static let locale = Locale(identifier: "fr_FR")

    static func date(_ iso: String) -> Date { ISODate.parse(iso)! }

    /// L'instant des fixtures : 5 minutes après `genere_a`.
    static let now = date("2030-03-12T16:07:00+01:00")
}
