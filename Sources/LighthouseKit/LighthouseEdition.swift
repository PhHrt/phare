import PhareUI
import SwiftUI

/// L'édition Lighthouse : les pages (Aujourd'hui, À caser, Échéances, Courrier) devant celles de Phare, la palette « Faisceau », un onglet
/// de réglages pour l'appairage. À poser dans `PhareHost.configuration` avant de lancer l'app.
public enum LighthouseEdition {
    @MainActor
    public static func configuration() -> PhareConfiguration {
        let store = LighthouseStore()
        return PhareConfiguration(
            appName: "Lighthouse",
            pageSources: [
                TodayPage(store: store), CastPage(store: store), DuesPage(store: store), MailPage(store: store),
            ],
            theme: Faisceau.theme,
            settingsTabs: [
                PhareSettingsTab(id: "lighthouse", title: "Lighthouse", systemImage: "lighthouse") {
                    AnyView(LighthouseSettings(store: store))
                }
            ], defaultLanguage: "fr")
    }
}
