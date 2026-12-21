import Foundation

extension LHListItem {
    /// Un en-tête (ou un groupe déplié) ne reste jamais seul en bas de liste : ce qu'il annonce est coupé.
    var isOrphanable: Bool {
        switch self {
        case .header: true
        case .group(let g): g.expanded
        default: false
        }
    }

    /// Ce que cet élément ajoute au « + N autres » quand il est coupé : une ligne, ou les tâches d'un groupe replié
    /// (celles d'un groupe déplié sont des lignes à part).
    var hiddenTasks: Int {
        switch self {
        case .row: 1
        case .group(let g): g.expanded ? 0 : g.count
        default: 0
        }
    }
}

/// Regroupement des tâches de mails par expéditeur : le titre est « action · source » (`MailTitle`).
public enum MailGrouping {
    /// La source : ce qui suit le dernier « · ». Sans « · » (ou vide), la tâche est seule.
    public static func source(of title: String) -> String? {
        guard let dot = title.lastIndex(of: "·") else { return nil }
        let source = title[title.index(after: dot)...].trimmingCharacters(in: .whitespaces)
        return source.isEmpty ? nil : source
    }

    /// L'action : ce qui précède le dernier « · » (le titre entier sans source).
    public static func action(of title: String) -> String {
        guard source(of: title) != nil, let dot = title.lastIndex(of: "·") else { return title }
        let action = title[..<dot].trimmingCharacters(in: .whitespaces)
        return action.isEmpty ? title : action
    }

    /// Clé de comparaison : sans casse ni accents.
    public static func key(of source: String) -> String {
        source.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
    }

    /// Les éléments de liste : un groupe (replié ou suivi de ses tâches) par source à 2 tâches ou plus, une ligne
    /// pour les autres, dans l'ordre de première apparition.
    static func items(
        _ tasks: [LHMailTask], expanded: Set<String>, row: (LHMailTask, _ title: String, _ indented: Bool) -> LHRow
    ) -> [LHListItem] {
        struct Entry {
            var source: String?
            var key: String?
            var tasks: [LHMailTask]
        }
        var order: [Entry] = []
        var index: [String: Int] = [:]
        for t in tasks {
            let title = MailTitle.clean(t.title)
            if let source = source(of: title) {
                let k = key(of: source)
                if let i = index[k] {
                    order[i].tasks.append(t)
                } else {
                    index[k] = order.count
                    order.append(Entry(source: source, key: k, tasks: [t]))
                }
            } else {
                order.append(Entry(source: nil, key: nil, tasks: [t]))
            }
        }
        var result: [LHListItem] = []
        for e in order {
            if e.tasks.count >= 2, let source = e.source, let key = e.key {
                let open = expanded.contains(key)
                result.append(.group(LHMailGroup(key: key, source: source, count: e.tasks.count, expanded: open)))
                if open {
                    for t in e.tasks { result.append(.row(row(t, action(of: MailTitle.clean(t.title)), true))) }
                }
            } else if let t = e.tasks.first {
                result.append(.row(row(t, MailTitle.clean(t.title), false)))
            }
        }
        return result
    }
}
