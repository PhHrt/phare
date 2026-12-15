import Foundation

/// Un jour de la semaine d'une habitude : `state` vaut « fait », « version_courte », « probable », « pas_fait »,
/// « rien » ou « a_venir » (un état inconnu est lu tel quel, puis montré comme « rien »).
public struct LHWeekDay: Equatable, Sendable, Decodable {
    public var day: String
    public var state: String

    public init(day: String = "", state: String = "rien") {
        self.day = day
        self.state = state
    }

    private enum K: String, CodingKey { case jour, etat }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(day: c.value(.jour, ""), state: c.value(.etat, "rien"))
    }
}

/// La semaine d'une habitude : sept pastilles, faits sur visés.
public struct LHWeek: Equatable, Sendable, Decodable {
    public var days: [LHWeekDay]
    public var done: Int
    public var target: Int

    public init(days: [LHWeekDay] = [], done: Int = 0, target: Int = 0) {
        self.days = days
        self.done = done
        self.target = target
    }

    private enum K: String, CodingKey { case jours, faits, vises }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(days: c.list(.jours), done: c.value(.faits, 0), target: c.value(.vises, 0))
    }
}

/// La série en cours : `unit` vaut « jours », « semaines » ou « séances » (jamais une série cassée, jamais un record).
public struct LHStreak: Equatable, Sendable, Decodable {
    public var value: Int
    public var unit: String

    public init(value: Int = 0, unit: String = "jours") {
        self.value = value
        self.unit = unit
    }

    private enum K: String, CodingKey { case valeur, unite }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(value: c.value(.valeur, 0), unit: c.value(.unite, "jours"))
    }
}

/// L'objectif chiffré d'une habitude, facultatif : « 20 / 30 min ».
public struct LHGoal: Equatable, Sendable, Decodable {
    public var value: Double
    public var target: Double
    public var unit: String
    public var step: Double

    public init(value: Double = 0, target: Double = 0, unit: String = "", step: Double = 1) {
        self.value = value
        self.target = target
        self.unit = unit
        self.step = step
    }

    private enum K: String, CodingKey { case valeur, cible, unite, pas }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            value: c.value(.valeur, 0), target: c.value(.cible, 0), unit: c.value(.unite, ""), step: c.value(.pas, 1))
    }
}

/// Une habitude suivie, avec où elle en est.
public struct LHHabit: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    public var glyph: String
    public var title: String
    /// Prévue aujourd'hui : elle figure dans la liste du jour.
    public var isDueToday: Bool
    /// `a_faire`, `prevu`, `fait`, `version_courte`, `probable`, `pas_fait` ou `pause`.
    public var state: String
    public var daysSince: Int?
    public var isLate: Bool
    public var streak: LHStreak?
    public var week: LHWeek
    public var goal: LHGoal?
    public var isPaused: Bool
    public var actions: [String]

    public init(
        id: String = "", glyph: String = "", title: String = "", isDueToday: Bool = false, state: String = "a_faire",
        daysSince: Int? = nil, isLate: Bool = false, streak: LHStreak? = nil, week: LHWeek = .init(),
        goal: LHGoal? = nil, isPaused: Bool = false, actions: [String] = []
    ) {
        self.id = id
        self.glyph = glyph
        self.title = title
        self.isDueToday = isDueToday
        self.state = state
        self.daysSince = daysSince
        self.isLate = isLate
        self.streak = streak
        self.week = week
        self.goal = goal
        self.isPaused = isPaused
        self.actions = actions
    }

    private enum K: String, CodingKey {
        case id, glyphe, titre, du_jour, etat, jours_depuis, en_retard, serie, semaine, objectif, pause, actions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        // `pause` : `null` ou absente = pas en pause ; un objet {du, au, raison} (ou `true`) = en pause.
        let paused: Bool
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .pause) {
            paused = flag
        } else {
            paused = c.contains(.pause) && ((try? c.decodeNil(forKey: .pause)) == false)
        }
        self.init(
            id: c.value(.id, ""), glyph: c.value(.glyphe, ""), title: c.value(.titre, ""),
            isDueToday: c.value(.du_jour, false), state: c.value(.etat, "a_faire"),
            daysSince: c.value(.jours_depuis, nil as Int?), isLate: c.value(.en_retard, false),
            streak: c.value(.serie, nil as LHStreak?), week: c.value(.semaine, LHWeek()),
            goal: c.value(.objectif, nil as LHGoal?), isPaused: paused, actions: c.value(.actions, []))
    }
}
