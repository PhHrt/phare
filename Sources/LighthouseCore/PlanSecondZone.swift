import Foundation

/// `calendrier.second_fuseau` : un second fuseau horaire à afficher discrètement (c'est Portal qui décide).
public struct LHSecondZone: Equatable, Sendable, Decodable {
    /// Nom IANA (« Europe/Paris »).
    public var zone: String
    /// Nom montré (« Paris »).
    public var name: String
    /// Décalage donné par Portal : minutes de ce fuseau par rapport à celui du Mac. Nil : calculé ici.
    public var offsetMinutes: Int?

    public init(zone: String = "", name: String = "", offsetMinutes: Int? = nil) {
        self.zone = zone
        self.name = name
        self.offsetMinutes = offsetMinutes
    }

    private enum K: String, CodingKey { case zone, nom, decalage_min }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            zone: c.value(.zone, ""), name: c.value(.nom, ""), offsetMinutes: c.value(.decalage_min, nil as Int?))
    }

    /// « Paris 08:12 (−7 h) » : nom, heure dans le fuseau (24 h), décalage avec le fuseau `local`.
    /// Nil quand le fuseau est inconnu : rien ne s'affiche.
    public func headerText(now: Date, local: TimeZone = .current) -> String? {
        guard let tz = TimeZone(identifier: zone) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let parts = cal.dateComponents([.hour, .minute], from: now)
        let clock = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        let minutes = offsetMinutes ?? (tz.secondsFromGMT(for: now) - local.secondsFromGMT(for: now)) / 60
        let label = name.isEmpty ? (zone.split(separator: "/").last.map(String.init) ?? zone) : name
        return "\(label) \(clock) (\(Self.offsetLabel(minutes: minutes)))"
    }

    /// « −7 h », « +5 h 30 », « même heure ».
    static func offsetLabel(minutes: Int) -> String {
        guard minutes != 0 else { return String(localized: "même heure") }
        let sign = minutes < 0 ? "−" : "+"
        let h = abs(minutes) / 60
        let m = abs(minutes) % 60
        return m == 0 ? "\(sign)\(h) h" : "\(sign)\(h) h \(String(format: "%02d", m))"
    }
}
