import LighthouseCore
import PhareCore
import PhareUI
import SwiftUI

/// L'édition Lighthouse : les pages (Calendrier, À caser, Échéances, Courrier) devant celles de Phare, la palette « Faisceau », un onglet
/// de réglages pour l'appairage. À poser dans `PhareHost.configuration` avant de lancer l'app.
public enum LighthouseEdition {
    @MainActor
    public static func configuration() -> PhareConfiguration {
        let store = LighthouseStore()
        // Une lecture dès le lancement : sinon la première ouverture du tiroir s'affichait vide, le temps que les
        // données de Portal arrivent (ensuite, le tiroir se rafraîchit à chaque ouverture, comme avant).
        Task { @MainActor in await store.refresh() }
        PhareHost.onDrawerEvent = { event in
            switch event {
            case .opened: store.reportUsage(.opened)
            case .pageShown(let id): if let usage = LHUsageEvent.pageShown(id.rawValue) { store.reportUsage(usage) }
            }
        }
        return PhareConfiguration(
            appName: "Lighthouse",
            pageSources: [
                CalendarPage(store: store), CastPage(store: store), DuesPage(store: store), MailPage(store: store),
            ],
            theme: Faisceau.theme,
            settingsTabs: [
                PhareSettingsTab(id: "lighthouse", title: "Lighthouse", systemImage: "lighthouse") {
                    AnyView(LighthouseSettings(store: store))
                }
            ], defaultLanguage: "fr")
    }
}
