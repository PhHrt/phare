import AppKit

/// Deux éditions de l'app ne tournent jamais ensemble (deux tiroirs, deux îles). Chaque édition annonce son
/// démarrage dans une notification distribuée ; l'édition qui doit céder la place s'arrête en la recevant, ou
/// au lancement si l'autre tourne déjà. Les noms viennent de l'Info.plist de l'app :
/// - `PharePostsLaunchNotification` : notification postée par cette édition au démarrage ;
/// - `PhareYieldsToBundleID` et `PhareYieldsToNotification` : l'autre édition, à qui celle-ci cède la place.
/// Sans ces clés (Phare d'origine sans autre édition installée), rien ne se passe.
@MainActor
enum EditionHandoff {
    private static var observer: NSObjectProtocol?

    private static func plist(_ key: String) -> String? {
        let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
        return (value?.isEmpty ?? true) ? nil : value
    }

    /// Faux : cette édition doit quitter, elle vient de le demander.
    static func start() -> Bool {
        if let other = plist("PhareYieldsToBundleID") {
            if !NSRunningApplication.runningApplications(withBundleIdentifier: other).isEmpty {
                DebugLog.write("édition : \(other) tourne déjà, on s'efface")
                NSApp.terminate(nil)
                return false
            }
            if let name = plist("PhareYieldsToNotification") {
                observer = DistributedNotificationCenter.default().addObserver(
                    forName: .init(name), object: nil, queue: .main
                ) { _ in
                    MainActor.assumeIsolated {
                        DebugLog.write("édition : l'autre a démarré, on s'efface")
                        NSApp.terminate(nil)
                    }
                }
            }
        }
        if let name = plist("PharePostsLaunchNotification") {
            DistributedNotificationCenter.default().postNotificationName(
                .init(name), object: nil, userInfo: nil, deliverImmediately: true)
        }
        return true
    }
}
