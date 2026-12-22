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

    private func context(availableHeight: CGFloat, now: Date) -> LHPlan.Context {
        LHPlan.Context(
            snapshot: store.feed.snapshot, status: store.feed.status, privacy: store.privacy, now: now,
            availableHeight: availableHeight, gestures: store.canAct, feedback: store.feedback,
            tasks: store.canActOnTasks, completing: store.completing,
            expandedMailGroups: store.expandedMailGroups, duplicates: store.canActOnDuplicates,
            expandedDuplicates: store.openBanner == .duplicates, busyDuplicates: store.busyDuplicates,
            duplicatesIndex: store.duplicatesIndex, sent: store.canActOnSent,
            expandedSent: store.openBanner == .sent, busySent: store.busySent, sentIndex: store.sentIndex)
    }

    /// Les cartes du plan, dessinées ; leurs boutons envoient leurs gestes au store.
    func drawn(_ plan: [LHCard]) -> [DrawerCard] {
        let perform: GestureHandler = { [store] request in Task { await store.perform(request) } }
        let toggle: GroupHandler = { [store] key in store.toggleMailGroup(key) }
        let toggleDuplicates: @MainActor () -> Void = { [store] in store.toggleBanner(.duplicates) }
        let toggleSent: @MainActor () -> Void = { [store] in store.toggleBanner(.sent) }
        let moveSent: GroupMoveHandler = { [store] step in store.moveSent(by: step) }
        let move: GroupMoveHandler = { [store] step in store.moveDuplicate(by: step) }
        let open: PageHandler = { PhareHost.showDrawerPage(DrawerPageID(rawValue: $0)) }
        return plan.enumerated().map { index, card in
            DrawerCard(spec: .init(id: index, size: card.size, height: card.height)) {
                LighthouseCardView(
                    card: card, perform: perform, openPage: open, toggleGroup: toggle,
                    toggleDuplicates: toggleDuplicates, moveDuplicate: move,
                    toggleSent: toggleSent, moveSent: moveSent)
            }
        }
    }

    func cards(availableHeight: CGFloat, now: Date) -> [DrawerCard] {
        drawn(plan(context(availableHeight: availableHeight, now: now)))
    }

    /// Les cartes de l'Aperçu de Phare : seule la page « À caser » en ajoute (une fois, pas une par page).
    func overviewPlan(availableHeight: CGFloat, now: Date) -> [LHCard] {
        LHPlan.overview(context(availableHeight: availableHeight, now: now))
    }

    func overviewCards(availableHeight: CGFloat, now: Date) -> [DrawerCard] { [] }

    func drawerDidOpen() { store.drawerDidOpen() }
    func drawerDidClose() { store.drawerDidClose() }

    /// Les pages qui dépendent d'une photo n'existent pas tant qu'on n'en a pas, ni si Portal ne les sert pas.
    func needsSnapshot(_ page: String) -> Bool {
        store.feed.snapshot == nil || !store.feed.serves(page: page)
    }
}

/// Calendrier : la page d'ouverture. Elle porte aussi l'état de la connexion tant qu'il n'y a pas de photo (pas
/// appairé, injoignable…) ; elle disparaît avec un Portal qui n'envoie pas encore le calendrier.
@MainActor
final class CalendarPage: LighthousePage {
    static let pageID = "calendrier"
    init(store: LighthouseStore) {
        super.init(id: Self.pageID, title: String(localized: "Calendrier"), store: store)
    }
    override var isEmpty: Bool {
        guard let snapshot = store.feed.snapshot else { return false }
        return snapshot.calendar == nil || !store.feed.serves(page: Self.pageID)
    }
    override func plan(_ context: LHPlan.Context) -> [LHCard] { LHPlan.calendar(context) }
}

@MainActor
final class DuesPage: LighthousePage {
    static let pageID = LHPlan.duesPageID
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

/// À caser : une carte par proposition d'habitude (trois au plus). C'est aussi elle qui ajoute à l'Aperçu de Phare
/// la question du jour et la carte « Habitudes ».
@MainActor
final class CastPage: LighthousePage {
    static let pageID = "a_caser"
    init(store: LighthouseStore) {
        super.init(id: Self.pageID, title: String(localized: "À caser"), store: store)
    }
    /// La page n'existe que s'il y a une proposition, un message de geste (et son ↶) ou des habitudes du jour à montrer.
    override var isEmpty: Bool {
        needsSnapshot(Self.pageID)
            || !LHPlan.hasCastContent(store.feed.snapshot, hasFeedback: store.feedback != nil)
    }
    override func plan(_ context: LHPlan.Context) -> [LHCard] { LHPlan.cast(context) }

    override func overviewCards(availableHeight: CGFloat, now: Date) -> [DrawerCard] {
        drawn(overviewPlan(availableHeight: availableHeight, now: now))
    }
}
