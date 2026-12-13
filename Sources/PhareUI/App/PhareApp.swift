import AppKit
import Carbon.HIToolbox
import PhareCore
import SwiftUI

/// Scène de l'app ; le point d'entrée de chaque édition (`@main` dans sa propre cible) la lance avec `PhareApp.main()`.
public struct PhareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage(Prefs.Key.showMenuBarIcon) private var showMenuBarIcon = true

    public init() {
        if let language = PhareHost.configuration.defaultLanguage, AppLanguage.current.isEmpty {
            AppLanguage.current = language
        }
        LegacyMigration.run()
        Prefs.registerDefaults()
    }

    public var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            Button(delegate.model.prompterOn ? "Fermer le prompteur" : "Prompteur") {
                delegate.model.prompterOn ? delegate.model.stopPrompter() : delegate.model.startPrompter()
            }
            Button("Ajouter une tâche dans l'Inbox") { delegate.model.beginTextEntry(.inbox) }
                .keyboardShortcut("i", modifiers: [.command, .option])
            Button("Historique du presse-papiers") { delegate.model.beginTextEntry(.clipboard) }
                .keyboardShortcut("v", modifiers: [.command, .option])
            Button("Envoyer le presse-papiers à l'iPhone") { PortalService.shared.sendClipboardToPhone() }
            Button(delegate.model.keepAwakeManual ? "Laisser le Mac se mettre en veille" : "Garder le Mac éveillé") {
                delegate.model.keepAwakeManual ? delegate.model.stopKeepAwake() : delegate.model.setKeepAwake(nil)
            }
            if AppUpdater.shared.isAvailable {
                Button("Rechercher les mises à jour…") { AppUpdater.shared.checkForUpdates() }
            }
            Divider()
            // Bouton plutôt que SettingsLink : la fenêtre doit passer devant les autres apps.
            Button("Réglages…") { delegate.model.openSettingsWindow() }
                .keyboardShortcut(",")
            Divider()
            Button("Quitter \(PhareHost.appName)") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(nsImage: PhareGlyph.image(height: 18))
                .accessibilityLabel(PhareHost.appName)
        }
        Settings {
            SettingsView().environment(delegate.model).environment(\.phareTheme, PhareHost.theme)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = IslandModel()
    var panel: IslandPanelController?
    var drawer: DrawerController?
    private var nowPlaying: NowPlayingProvider?
    private var battery: BatteryProvider?
    private var lyrics: LyricsProvider?
    private var audio: AudioOutputProvider?
    private var weather: WeatherProvider?
    private var focus: FocusProvider?
    private var eq: EQEngine?
    var lockScreen: LockScreenController?
    private let arrival = PortalArrivalController()
    private var agentSignals: AgentSignalCenter?
    private var agentAlerts: AgentAlertProvider?
    private var agentActivity: AgentActivityProvider?
    private var agentPermissions: AgentPermissionProvider?
    private var agenda: AgendaProvider?
    private var shelf: ShelfProvider?
    private var callDevices: CallDevicesProvider?
    private var shortcuts: ShortcutsProvider?
    private var claudeUsage: ClaudeUsageProvider?
    private var levels: LevelHUDProvider?
    private var keepAwake: KeepAwakeProvider?
    private var stats: SystemStatsProvider?
    var flightWeather: FlightWeatherProvider?
    var mediaKeys: MediaKeyInterceptor?
    private var quickAddHotKey: GlobalHotKey?
    private var clipboardHotKey: GlobalHotKey?
    private var clipboard: ClipboardProvider?
    var convertWheel: ConvertWheelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // La langue par défaut de l'édition vient d'être posée (voir `init`) : macOS ne la prend qu'au lancement
        // suivant, on se relance une seule fois.
        if let language = PhareHost.configuration.defaultLanguage,
            Bundle.main.preferredLocalizations.first != language,
            !UserDefaults.standard.bool(forKey: "defaultLanguageRelaunched")
        {
            UserDefaults.standard.set(true, forKey: "defaultLanguageRelaunched")
            AppLanguage.relaunch()
            return
        }
        // Une autre édition de l'app tourne déjà (ou démarre) : celle-ci s'efface, il n'y a qu'un tiroir à la fois.
        guard EditionHandoff.start() else { return }
        let islandPanel = IslandPanelController(model: model)
        panel = islandPanel
        drawer = DrawerController(sharing: islandPanel, islandModel: model)

        let lp = LyricsProvider(model: model)
        lyrics = lp

        let np = NowPlayingProvider(model: model)
        np.onChange = { [weak lp] track in lp?.trackChanged(track) }
        np.start()
        nowPlaying = np

        let ap = AudioOutputProvider(model: model)
        ap.start()
        audio = ap

        let wp = WeatherProvider(model: model)
        wp.start()
        weather = wp

        let fp = FocusProvider(model: model)
        fp.start()
        focus = fp

        let engine = EQEngine()
        engine.start()
        eq = engine

        let lock = LockScreenController(model: model)
        lock.start()
        lockScreen = lock

        let portal = PortalService.shared
        portal.model = model
        portal.onArrival = { [weak self] item in self?.arrival.show(item) }
        portal.applyPreference()

        let ag = AgendaProvider(model: model)
        ag.start()
        agenda = ag

        let sp = ShelfProvider(model: model)
        sp.start()
        shelf = sp

        shortcuts = ShortcutsProvider(model: model)

        // ⌥⌘I, de n'importe où : ouvre l'île sur l'ajout rapide.
        if Prefs.quickAdd {
            quickAddHotKey = GlobalHotKey(id: 1, keyCode: kVK_ANSI_I, modifiers: cmdKey | optionKey) { [weak self] in
                self?.model.beginTextEntry(.inbox)
            }
        }

        let wheel = ConvertWheelController(model: model)
        wheel.start()
        convertWheel = wheel

        let cb = ClipboardProvider(model: model)
        cb.start()
        clipboard = cb
        // ⌥⌘V, de n'importe où : ouvre l'historique du presse-papiers, que la fonction vive dans l'île ou le tiroir.
        if Prefs.clipboardHistory {
            clipboardHotKey = GlobalHotKey(id: 2, keyCode: kVK_ANSI_V, modifiers: cmdKey | optionKey) { [weak self] in
                self?.model.beginTextEntry(.clipboard)
            }
        }

        let st = SystemStatsProvider(model: model)
        st.start()
        stats = st

        let keys = MediaKeyInterceptor(model: model)
        keys.start()
        mediaKeys = keys

        let fw = FlightWeatherProvider(model: model)
        fw.start()
        flightWeather = fw

        let awake = KeepAwakeProvider(model: model)
        awake.start()
        keepAwake = awake

        let lv = LevelHUDProvider(model: model)
        lv.start()
        levels = lv

        let calls = CallDevicesProvider(model: model)
        calls.start()
        callDevices = calls

        let bat = BatteryProvider(model: model)
        bat.start()
        battery = bat

        let signals = AgentSignalCenter()
        let alerts = AgentAlertProvider(model: model)
        let activity = AgentActivityProvider(model: model)
        let permissions = AgentPermissionProvider(model: model)
        signals.subscribe { [weak alerts] in alerts?.handle($0) }
        signals.subscribe { [weak activity] in activity?.handle($0) }
        signals.subscribe { [weak permissions] in permissions?.handle($0) }
        let usage = ClaudeUsageProvider(model: model)
        signals.subscribe { [weak usage] in usage?.handle($0) }
        usage.start()
        claudeUsage = usage
        signals.start()
        activity.start()
        permissions.start()
        agentSignals = signals
        agentAlerts = alerts
        agentActivity = activity
        agentPermissions = permissions

        AgentConnector.refreshIfConnected()
        AppUpdater.shared.start(model: model)

        // Premier lancement : l'accueil sort de l'encoche, après un court instant.
        if !Prefs.onboardingDone {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.model.startOnboarding() }
        }

        startDebugCommands()
    }

    func applicationWillTerminate(_ notification: Notification) {
        nowPlaying?.stop()
        callDevices?.stop()
        keepAwake?.stop()
        eq?.stop()
        agentPermissions?.stop()
        agentSignals?.stop()
    }
}
