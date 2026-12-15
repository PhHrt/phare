import Foundation

/// Un créneau possible : de `start` à `end`.
public struct LHSlot: Equatable, Sendable, Decodable {
    public var start: Date?
    public var end: Date?

    public init(start: Date? = nil, end: Date? = nil) {
        self.start = start
        self.end = end
    }

    private enum K: String, CodingKey { case debut, fin }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(start: c.date(.debut), end: c.date(.fin))
    }
}

/// Un lien que la proposition peut ouvrir (une réservation, par exemple).
public struct LHExternalAction: Equatable, Sendable, Decodable {
    public var label: String
    public var url: String

    public init(label: String = "", url: String = "") {
        self.label = label
        self.url = url
    }

    private enum K: String, CodingKey { case libelle, url }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(label: c.value(.libelle, ""), url: c.value(.url, ""))
    }

    /// L'adresse à ouvrir : seulement `http` ou `https`, avec un hôte, sans identifiants. Tout autre schéma
    /// (`file:`, `javascript:`, une application) est refusé : le lien vient d'un serveur, pas de Paul.
    public var safeURL: URL? {
        guard let url = URL(string: url.trimmingCharacters(in: .whitespaces)),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            let host = url.host, !host.isEmpty, url.user == nil, url.password == nil
        else { return nil }
        return url
    }
}

/// Une proposition de la page « À caser » : une habitude à poser dans un créneau libre.
public struct LHProposal: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    public var type: String
    /// L'habitude visée (« vol », « russe »).
    public var habit: String
    public var glyph: String
    public var title: String
    public var phrase: String
    public var reason: String
    public var conditions: String?
    /// Version courte de l'habitude.
    public var isShort: Bool
    public var start: Date?
    public var end: Date?
    public var otherSlots: [LHSlot]
    /// Les gestes que Portal propose : poser, autre_heure, plus_tard, pas_cette_fois, pas_utile, ouvrir.
    public var actions: [String]
    public var score: Double
    public var isFeatured: Bool
    /// Le titre peut nommer un correspondant : à masquer pendant un partage d'écran.
    public var isSensitive: Bool
    public var external: LHExternalAction?

    public init(
        id: String = "", type: String = "habitude", habit: String = "", glyph: String = "", title: String = "",
        phrase: String = "", reason: String = "", conditions: String? = nil, isShort: Bool = false,
        start: Date? = nil, end: Date? = nil, otherSlots: [LHSlot] = [], actions: [String] = [], score: Double = 0,
        isFeatured: Bool = false, isSensitive: Bool = false, external: LHExternalAction? = nil
    ) {
        self.id = id
        self.type = type
        self.habit = habit
        self.glyph = glyph
        self.title = title
        self.phrase = phrase
        self.reason = reason
        self.conditions = conditions
        self.isShort = isShort
        self.start = start
        self.end = end
        self.otherSlots = otherSlots
        self.actions = actions
        self.score = score
        self.isFeatured = isFeatured
        self.isSensitive = isSensitive
        self.external = external
    }

    private enum K: String, CodingKey {
        case id, type, habitude, glyphe, titre, phrase, raison, conditions, courte, debut, fin, autres_creneaux
        case actions, score, vedette, sensible, action_externe
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let conditions: String = c.value(.conditions, "")
        self.init(
            id: c.value(.id, ""), type: c.value(.type, "habitude"), habit: c.value(.habitude, ""),
            glyph: c.value(.glyphe, ""), title: c.value(.titre, ""), phrase: c.value(.phrase, ""),
            reason: c.value(.raison, ""), conditions: conditions.isEmpty ? nil : conditions,
            isShort: c.value(.courte, false), start: c.date(.debut), end: c.date(.fin),
            otherSlots: c.list(.autres_creneaux), actions: c.value(.actions, []), score: c.value(.score, 0),
            isFeatured: c.value(.vedette, false), isSensitive: c.value(.sensible, false),
            external: c.value(.action_externe, nil as LHExternalAction?))
    }

    /// La même proposition, avancée de `seconds` (captures d'écran avec les données de test).
    func shifted(by seconds: TimeInterval) -> LHProposal {
        var p = self
        p.start = start?.addingTimeInterval(seconds)
        p.end = end?.addingTimeInterval(seconds)
        p.otherSlots = otherSlots.map {
            LHSlot(start: $0.start?.addingTimeInterval(seconds), end: $0.end?.addingTimeInterval(seconds))
        }
        return p
    }
}

/// `aujourdhui.question` : « Russe fait ce matin ? » avec ses réponses.
public struct LHQuestion: Equatable, Sendable, Decodable {
    public var id: String
    public var text: String
    public var actions: [String]

    public init(id: String = "", text: String = "", actions: [String] = []) {
        self.id = id
        self.text = text
        self.actions = actions
    }

    private enum K: String, CodingKey { case id, texte, actions }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(id: c.value(.id, ""), text: c.value(.texte, ""), actions: c.value(.actions, []))
    }
}
