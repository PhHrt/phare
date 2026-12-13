import LighthouseCore
import PhareCore
import PhareUI
import SwiftUI

/// Une page du tiroir de Lighthouse : le plan de ses cartes (pur, dans `LighthouseCore`) mis en vues.
@MainActor
class LighthousePage: DrawerPageSource {
    nonisolated let id: DrawerPageID
    nonisolated let title: String
    let store: LighthouseStore

    init(id: String, title: String, store: LighthouseStore) {
        self.id = DrawerPageID(rawValue: id)
        self.title = title
        self.store = store
    }

    var isEmpty: Bool { false }

    func plan(_ context: LHPlan.Context) -> [LHCard] { [] }

    func cards(availableHeight: CGFloat, now: Date) -> [DrawerCard] {
        let context = LHPlan.Context(
            snapshot: store.feed.snapshot, status: store.feed.status, privacy: store.privacy, now: now,
            availableHeight: availableHeight)
        return plan(context).enumerated().map { index, card in
            DrawerCard(spec: .init(id: index, size: card.size, height: card.height)) { LighthouseCardView(card: card) }
        }
    }

    func drawerDidOpen() { store.drawerDidOpen() }
    func drawerDidClose() { store.drawerDidClose() }

    /// Les pages qui dépendent d'une photo n'existent pas tant qu'on n'en a pas, ni si Portal ne les sert pas.
    func needsSnapshot(_ page: String) -> Bool {
        store.feed.snapshot == nil || !store.feed.serves(page: page)
    }
}

/// Aujourd'hui : la page d'ouverture, elle montre toujours quelque chose (au moins l'état de la connexion).
@MainActor
final class TodayPage: LighthousePage {
    static let pageID = "aujourdhui"
    init(store: LighthouseStore) {
        super.init(id: Self.pageID, title: String(localized: "Aujourd'hui"), store: store)
    }
    override func plan(_ context: LHPlan.Context) -> [LHCard] { LHPlan.today(context) }
}

@MainActor
final class DuesPage: LighthousePage {
    static let pageID = "echeances"
    init(store: LighthouseStore) {
        super.init(id: Self.pageID, title: String(localized: "Échéances"), store: store)
    }
    override var isEmpty: Bool { needsSnapshot(Self.pageID) }
    override func plan(_ context: LHPlan.Context) -> [LHCard] { LHPlan.dues(context) }
}

@MainActor
final class MailPage: LighthousePage {
    static let pageID = "courrier"
    init(store: LighthouseStore) {
        super.init(id: Self.pageID, title: String(localized: "Courrier"), store: store)
    }
    override var isEmpty: Bool { needsSnapshot(Self.pageID) }
    override func plan(_ context: LHPlan.Context) -> [LHCard] { LHPlan.mail(context) }
}
