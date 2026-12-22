import Foundation

/// Le contrat v1 de l'API locale de Portal (`GET /api/lh/tiroir` et `GET /api/lh/etat`), lu avec tolérance :
/// un champ inconnu est ignoré, un champ absent ou illisible prend sa valeur par défaut, une version plus récente
/// que celle qu'on connaît est signalée mais lue quand même. Seule une réponse qui n'est pas un objet JSON échoue.
public enum Contract {
    /// La version du contrat que ce code comprend.
    public static let supportedVersion = 1
}

extension KeyedDecodingContainer {
    /// La valeur de `key`, ou `fallback` si elle manque ou n'a pas le bon type.
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }

    /// Une date ISO 8601 avec fuseau, ou nil.
    func date(_ key: Key) -> Date? {
        (try? decodeIfPresent(String.self, forKey: key)).flatMap(ISODate.parse)
    }

    /// Un tableau dont les éléments illisibles sont écartés un à un.
    func list<T: Decodable>(_ key: Key) -> [T] {
        ((try? decodeIfPresent([Lossy<T>].self, forKey: key)) ?? nil)?.compactMap(\.value) ?? []
    }
}

private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

/// Lecture des heures du contrat : ISO 8601 avec fuseau, avec ou sans fractions de seconde.
public enum ISODate {
    public static func parse(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let d = plain.date(from: text) { return d }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    /// L'inverse : une heure ISO 8601 avec fuseau (celui de l'appareil), pour le corps des gestes.
    public static func format(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = timeZone
        return f.string(from: date)
    }

    /// Un jour « AAAA-MM-JJ » dans le calendrier donné.
    public static func day(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Un rendez-vous.
public struct LHEvent: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    public var title: String
    public var start: Date?
    public var end: Date?
    public var place: String
    /// Heure à laquelle partir, et durée du trajet : seulement si Portal les connaît.
    public var leaveAt: Date?
    public var travelMinutes: Int?
    /// Une fiche de préparation est prête.
    public var hasSheet: Bool

    public init(
        id: String = "", title: String = "", start: Date? = nil, end: Date? = nil, place: String = "",
        leaveAt: Date? = nil, travelMinutes: Int? = nil, hasSheet: Bool = false
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.place = place
        self.leaveAt = leaveAt
        self.travelMinutes = travelMinutes
        self.hasSheet = hasSheet
    }

    private enum K: String, CodingKey {
        case id = "id_evenement", titre, debut, fin, lieu, partir_a, trajet_min, fiche
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            id: c.value(.id, ""), title: c.value(.titre, ""), start: c.date(.debut), end: c.date(.fin),
            place: c.value(.lieu, ""), leaveAt: c.date(.partir_a), travelMinutes: c.value(.trajet_min, nil as Int?),
            hasSheet: c.value(.fiche, false))
    }
}

/// D'où vient une échéance : une tâche (Rappels) ou l'école (tirée d'un mail, sans tâche derrière).
public enum LHDueOrigin: String, Equatable, Sendable {
    case task = "tache"
    case school = "ecole"
}

/// Une tâche à échéance.
public struct LHDue: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    public var title: String
    /// Nom de la liste (Rappels), tel que Portal le donne.
    public var list: String
    public var due: Date?
    /// L'échéance a une heure précise (sinon : dans la journée).
    public var hasTime: Bool
    public var isLate: Bool
    /// Rien dans le calendrier « Portal » ne la nomme.
    public var hasNoSlot: Bool
    /// Adresse du mail d'où la tâche est tirée (`message://…`), s'il y en a un.
    public var mailLink: String?
    /// Tâche ou échéance d'école. Absent (ancien Portal) ou inconnu : une tâche.
    public var origin: LHDueOrigin

    public var isSchool: Bool { origin == .school }

    public init(
        id: String = "", title: String = "", list: String = "", due: Date? = nil, hasTime: Bool = false,
        isLate: Bool = false, hasNoSlot: Bool = false, mailLink: String? = nil, origin: LHDueOrigin = .task
    ) {
        self.origin = origin
        self.mailLink = mailLink
        self.id = id
        self.title = title
        self.list = list
        self.due = due
        self.hasTime = hasTime
        self.isLate = isLate
        self.hasNoSlot = hasNoSlot
    }

    private enum K: String, CodingKey {
        case id_tache, titre, liste, echeance, heure, en_retard, sans_creneau, lien_mail, origine
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            id: c.value(.id_tache, ""), title: c.value(.titre, ""), list: c.value(.liste, ""), due: c.date(.echeance),
            hasTime: c.value(.heure, false), isLate: c.value(.en_retard, false),
            hasNoSlot: c.value(.sans_creneau, false), mailLink: c.value(.lien_mail, nil as String?),
            origin: (c.value(.origine, nil as String?)).flatMap(LHDueOrigin.init(rawValue:)) ?? .task)
    }
}

/// Une validité qui expire (licence, visite…).
public struct LHValidity: Equatable, Sendable, Decodable {
    public var name: String
    public var days: Int?

    public init(name: String = "", days: Int? = nil) {
        self.name = name
        self.days = days
    }

    private enum K: String, CodingKey { case nom, jours }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(name: c.value(.nom, ""), days: c.value(.jours, nil as Int?))
    }
}

/// Une tâche tirée d'un mail : le titre seulement, jamais d'objet ni d'expéditeur.
public struct LHMailTask: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    public var title: String
    public var due: Date?
    /// Le titre peut nommer un service ou un correspondant : à masquer pendant un partage d'écran.
    public var isSensitive: Bool
    /// Adresse du mail d'où la tâche est tirée (`message://…`), s'il y en a un.
    public var mailLink: String?

    public init(
        id: String = "", title: String = "", due: Date? = nil, isSensitive: Bool = true, mailLink: String? = nil
    ) {
        self.mailLink = mailLink
        self.id = id
        self.title = title
        self.due = due
        self.isSensitive = isSensitive
    }

    private enum K: String, CodingKey { case id_tache, titre, echeance, sensible, lien_mail }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        // Sans indication, on masque : mieux vaut cacher un titre inoffensif qu'en montrer un sensible.
        self.init(
            id: c.value(.id_tache, ""), title: c.value(.titre, ""), due: c.date(.echeance),
            isSensitive: c.value(.sensible, true), mailLink: c.value(.lien_mail, nil as String?))
    }
}

/// Ce qui est « d'aujourd'hui » : le prochain rendez-vous, la suite, les chiffres.
public struct LHToday: Equatable, Sendable, Decodable {
    public var next: LHEvent?
    public var following: [LHEvent]
    public var freeMinutes: Int?
    public var dueCount: Int
    public var lateCount: Int
    /// « Russe fait ce matin ? » : une question en attente (lot 3), ou nil.
    public var question: LHQuestion?

    public init(
        next: LHEvent? = nil, following: [LHEvent] = [], freeMinutes: Int? = nil, dueCount: Int = 0, lateCount: Int = 0,
        question: LHQuestion? = nil
    ) {
        self.question = question
        self.next = next
        self.following = following
        self.freeMinutes = freeMinutes
        self.dueCount = dueCount
        self.lateCount = lateCount
    }

    private enum K: String, CodingKey { case prochain, suite, temps_libre_min, dues, en_retard, question }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            next: c.value(.prochain, nil as LHEvent?), following: c.list(.suite),
            freeMinutes: c.value(.temps_libre_min, nil as Int?), dueCount: c.value(.dues, 0),
            lateCount: c.value(.en_retard, 0), question: c.value(.question, nil as LHQuestion?))
    }
}

/// Le courrier, sans objet ni expéditeur : deux compteurs sur 24 h et les tâches tirées des mails.
public struct LHMail: Equatable, Sendable, Decodable {
    public var urgent24h: Int
    public var important24h: Int
    public var tasks: [LHMailTask]

    public init(urgent24h: Int = 0, important24h: Int = 0, tasks: [LHMailTask] = []) {
        self.urgent24h = urgent24h
        self.important24h = important24h
        self.tasks = tasks
    }

    private enum K: String, CodingKey { case urgents_24h, importants_24h, taches }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            urgent24h: c.value(.urgents_24h, 0), important24h: c.value(.importants_24h, 0), tasks: c.list(.taches))
    }
}

/// Depuis quand chaque source est à jour.
public struct LHFreshness: Equatable, Sendable, Decodable {
    public var agenda: Date?
    public var tasks: Date?
    public var mail: Date?

    public init(agenda: Date? = nil, tasks: Date? = nil, mail: Date? = nil) {
        self.agenda = agenda
        self.tasks = tasks
        self.mail = mail
    }

    private enum K: String, CodingKey { case agenda, taches, mails }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(agenda: c.date(.agenda), tasks: c.date(.taches), mail: c.date(.mails))
    }
}

/// La photo du tiroir : tout ce que les pages montrent, en un appel.
public struct LHSnapshot: Equatable, Sendable, Decodable {
    public var version: Int
    public var generatedAt: Date?
    public var freshness: LHFreshness
    public var today: LHToday
    public var dues: [LHDue]
    public var validities: [LHValidity]
    public var mail: LHMail
    /// Les propositions d'habitudes à poser (page « À caser », lot 3) ; vide avec un Portal plus ancien.
    public var toCast: [LHProposal]
    /// Le suivi des habitudes (lot 3) ; vide avec un Portal plus ancien.
    public var habits: [LHHabit]
    /// Le calendrier (aujourd'hui et les jours suivants) ; nil avec un Portal plus ancien : la page n'existe alors pas.
    public var calendar: LHCalendar?
    /// Les groupes de tâches 📧 en doublon proposés au regroupement ; vide avec un Portal plus ancien.
    public var duplicates: [LHDuplicateGroup]
    /// Ce que Portal tire des mails envoyés ; vide avec un Portal plus ancien.
    public var sent: LHSent

    /// Portal parle un contrat plus récent que celui-ci : les champs connus sont lus, le reste ignoré.
    public var isFromNewerContract: Bool { version > Contract.supportedVersion }

    public init(
        version: Int = Contract.supportedVersion, generatedAt: Date? = nil, freshness: LHFreshness = .init(),
        today: LHToday = .init(), dues: [LHDue] = [], validities: [LHValidity] = [], mail: LHMail = .init(),
        toCast: [LHProposal] = [], habits: [LHHabit] = [], calendar: LHCalendar? = nil,
        duplicates: [LHDuplicateGroup] = [], sent: LHSent = .init()
    ) {
        self.sent = sent
        self.duplicates = duplicates
        self.calendar = calendar
        self.toCast = toCast
        self.habits = habits
        self.version = version
        self.generatedAt = generatedAt
        self.freshness = freshness
        self.today = today
        self.dues = dues
        self.validities = validities
        self.mail = mail
    }

    private enum K: String, CodingKey {
        case version, genere_a, fraicheur, aujourdhui, echeances, validites, courrier, a_caser, habitudes, calendrier,
            doublons, envoyes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            version: c.value(.version, Contract.supportedVersion), generatedAt: c.date(.genere_a),
            freshness: c.value(.fraicheur, LHFreshness()), today: c.value(.aujourdhui, LHToday()),
            dues: c.list(.echeances), validities: c.list(.validites), mail: c.value(.courrier, LHMail()),
            toCast: c.list(.a_caser), habits: c.list(.habitudes),
            calendar: c.value(.calendrier, nil as LHCalendar?), duplicates: c.list(.doublons),
            sent: c.value(.envoyes, LHSent()))
    }

    /// Lit une réponse de `/api/lh/tiroir`. Échoue seulement si ce n'est pas un objet JSON.
    public static func decode(_ data: Data) throws -> LHSnapshot {
        try JSONDecoder().decode(LHSnapshot.self, from: data)
    }
}

/// `GET /api/lh/etat` : versions servies, pages et modules actifs.
public struct LHServerState: Equatable, Sendable, Decodable {
    public var version: Int
    public var servedVersions: [Int]
    /// Identifiants des pages que Portal sait remplir (« calendrier », « echeances », « courrier »). Vide : inconnu.
    public var pages: [String]
    /// Ce que le jeton sait faire (« lire », « gestes »). Vide : inconnu, donc rien d'écrit.
    public var capabilities: [String]

    public init(
        version: Int = Contract.supportedVersion, servedVersions: [Int] = [], pages: [String] = [],
        capabilities: [String] = []
    ) {
        self.capabilities = capabilities
        self.version = version
        self.servedVersions = servedVersions
        self.pages = pages
    }

    private enum K: String, CodingKey { case version, versions_servies, pages, capacites }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            version: c.value(.version, Contract.supportedVersion), servedVersions: c.value(.versions_servies, []),
            pages: c.value(.pages, []), capabilities: c.value(.capacites, []))
    }

    /// Le jeton peut faire cela (« gestes » : poser, noter, annuler).
    public func supports(_ capability: String) -> Bool { capabilities.contains(capability) }

    /// Portal sert encore la version que ce code comprend (liste absente : on suppose que oui).
    public var servesSupportedVersion: Bool {
        servedVersions.isEmpty || servedVersions.contains(Contract.supportedVersion)
    }

    /// Portal remplit cette page (liste absente : on suppose que oui).
    public func serves(page: String) -> Bool { pages.isEmpty || pages.contains(page) }

    public static func decode(_ data: Data) throws -> LHServerState {
        try JSONDecoder().decode(LHServerState.self, from: data)
    }
}

extension LHSnapshot {
    /// La même photo, avancée (ou reculée) de `seconds` : toutes les heures bougent ensemble. Sert aux captures
    /// d'écran avec les données de test, dont les dates sont fixes.
    public func shifted(by seconds: TimeInterval) -> LHSnapshot {
        func move(_ d: Date?) -> Date? { d?.addingTimeInterval(seconds) }
        func move(_ e: LHEvent) -> LHEvent {
            var e = e
            e.start = move(e.start)
            e.end = move(e.end)
            e.leaveAt = move(e.leaveAt)
            return e
        }
        var s = self
        s.generatedAt = move(generatedAt)
        s.freshness = LHFreshness(
            agenda: move(freshness.agenda), tasks: move(freshness.tasks), mail: move(freshness.mail))
        s.today.next = today.next.map(move)
        s.today.following = today.following.map(move)
        s.dues = dues.map {
            var d = $0
            d.due = move(d.due)
            return d
        }
        s.mail.tasks = mail.tasks.map {
            var t = $0
            t.due = move(t.due)
            return t
        }
        s.sent = sent.shifted(by: seconds)
        s.toCast = toCast.map { $0.shifted(by: seconds) }
        s.calendar = calendar.map {
            LHCalendar(
                items: $0.items.map {
                    var i = $0
                    i.start = i.start.addingTimeInterval(seconds)
                    i.end = move(i.end)
                    return i
                }, secondZone: $0.secondZone)
        }
        return s
    }
}
