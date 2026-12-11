import PhareCore
import SwiftUI

/// Racine SwiftUI : la forme (noire, claire ou en verre selon le thème), dimensionnée selon le mode, et son contenu.
struct IslandView: View {
    @Environment(IslandModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Prefs.Key.theme) private var themeRaw = Prefs.Theme.dark.rawValue
    @AppStorage(Prefs.Key.albumGlow) private var albumGlow = true

    /// Ouverture : ressort souple, à peine élastique. Fermeture : plus courte et sans rebond, l'île rentre dans l'encoche.
    /// Façon Dynamic Phare : l'île jaillit de l'encoche avec un léger rebond, et y rentre vite, à peine élastique.
    private static let openSpring = Animation.spring(duration: 0.5, bounce: 0.26)
    private static let closeSpring = Animation.spring(duration: 0.36, bounce: 0.1)
    /// Changement de taille sans changer de mode (un bloc apparaît, une ligne de paroles) : doux et sans rebond.
    private static let resizeSpring = Animation.spring(response: 0.35, dampingFraction: 0.9)
    /// Apparition du contenu, une fois la forme lancée.
    private static let contentFade = Animation.easeOut(duration: 0.2)

    private var theme: Prefs.Theme { Prefs.Theme(rawValue: themeRaw) ?? .dark }
    /// Lueur de la pochette : pendant la lecture, île compacte ou ouverte (ni au repos ni dans le prompteur).
    private var glowActive: Bool {
        albumGlow && Prefs.showMusic && model.nowPlaying?.isPlaying == true
            && (model.mode == .compact || model.mode == .expanded)
    }

    private var modeSpring: Animation {
        switch model.mode {
        case .expanded, .prompter: Self.openSpring
        case .compact, .idle: Self.closeSpring
        }
    }

    var body: some View {
        let size = model.islandSize
        let expanded = model.mode == .expanded || model.mode == .prompter
        let shape = NotchShape(topRadius: Layout.topFlare, bottomRadius: expanded ? 30 : model.notch.height * 0.42)

        // Seule la forme change de taille image par image (peu coûteux) ; le contenu est mis en page une fois,
        // à sa taille finale, et apparaît en fondu. Le recalculer à chaque image faisait saccader l'animation.
        Color.clear
            .frame(width: size.width + 2 * Layout.topFlare, height: size.height)
            .background(alignment: .top) { background(shape: shape, expanded: expanded) }
            .overlay(alignment: .top) {
                content
                    .animation(Self.contentFade, value: model.mode)
                    .padding(.horizontal, Layout.topFlare)
                    .frame(width: size.width + 2 * Layout.topFlare, height: size.height, alignment: .top)
                    .animation(nil, value: size)
                    .environment(\.colorScheme, model.mode == .expanded && theme == .light ? .light : .dark)
                    .glassLegibility(model.mode == .expanded && theme == .glass)
            }
            .clipped()
            // Liseré d'action : posé par-dessus l'île, rien à l'écran tant qu'aucun balayage ne tourne.
            .overlay(alignment: .top) { ActionSweep(shape: shape, trigger: model.actionSweep) }
            // La lueur déborde de la forme : posée après `clipped()`, derrière tout le reste.
            .background(alignment: .top) {
                AlbumGlow(shape: shape, color: model.nowPlaying?.accent, active: glowActive)
            }
            .contentShape(NotchShape(topRadius: Layout.topFlare, bottomRadius: 20))
            .onTapGesture {
                // Un clic sur le bouton AirPlay remonte jusqu'ici : sans ce garde-fou, il refermait l'île.
                // Prompteur : un clic met en pause ou reprend, l'île reste ouverte.
                if model.mode == .prompter {
                    model.togglePrompterPause()
                    return
                }
                if model.isExpanded, model.ignoresIslandTap {
                    DebugLog.write("tap ignoré (AirPlay ou popup)")
                    return
                }
                model.isExpanded.toggle()
                DebugLog.write("tap -> \(model.isExpanded ? "ouvre" : "ferme")")
                if model.isExpanded, Prefs.haptics { Haptics.tap() }
            }
            .onDrop(
                of: [.fileURL],
                isTargeted: Binding(
                    get: { model.shelfTargeted },
                    set: { model.shelfTargeted = Prefs.shelf && $0 }
                )
            ) { providers in
                model.acceptShelfDrop(providers) {
                    // Les fichiers se retrouvent dans la Bibliothèque du tiroir, qui s'ouvre sur eux.
                    model.openLibraryDrawer()
                }
            }
            .contextMenu {
                Button("Réglages…") { SettingsWindow.show(openSettings) }
                if AppUpdater.shared.isAvailable {
                    Button("Rechercher les mises à jour…") { AppUpdater.shared.checkForUpdates() }
                }
                Divider()
                Button("Quitter Phare") { NSApp.terminate(nil) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onAppear { model.openSettingsWindow = { SettingsWindow.show(openSettings) } }
            // Le modificateur le plus proche de la vue l'emporte : un changement de mode garde son propre ressort,
            // même si la taille change en même temps.
            .animation(.easeOut(duration: 0.18), value: model.levelHUD)
            .animation(Self.openSpring, value: model.toast)
            .animation(modeSpring, value: model.mode)
            .animation(Self.resizeSpring, value: size)
    }

    /// Au repos et en compact l'île reste noire pour se fondre dans l'encoche ; le thème s'applique à la vue ouverte.
    /// Le fond noir est une seule et même forme dans tous les états : elle suit l'animation de taille sans fondu
    /// enchaîné. Le verre et le thème clair se posent par-dessus quand l'île est ouverte.
    private func background(shape: NotchShape, expanded: Bool) -> some View {
        let themed = expanded && model.mode != .prompter && theme != .dark
        // Sans encoche, au repos : invisible, sauf au survol (on montre où cliquer). L'effacement attend que la
        // forme soit rentrée, sinon le contenu flotterait un instant sans fond pendant la fermeture.
        let hidden = model.mode == .idle && model.hidesWhenIdle && !model.isHovering
        // En verre, le noir s'efface une fois l'île ouverte : sinon le verre, posé dessus, ne laisse rien voir.
        let glassOpen = themed && theme == .glass
        return ZStack(alignment: .top) {
            shape.fill(.black)
                .opacity(glassOpen ? 0 : 1)
                .shadow(color: .black.opacity(expanded && !glassOpen ? 0.35 : 0), radius: 14, y: 6)
                .animation(glassOpen ? .easeOut(duration: 0.3).delay(0.08) : .easeOut(duration: 0.1), value: glassOpen)
            if themed { themedBackground(shape: shape).transition(.opacity) }
        }
        .opacity(hidden ? 0 : 1)
        .animation(hidden ? .easeOut(duration: 0.2).delay(0.28) : .easeOut(duration: 0.08), value: hidden)
    }

    @ViewBuilder
    private func themedBackground(shape: NotchShape) -> some View {
        switch theme {
        case .glass:
            // Liquid Glass d'Apple : le fond d'écran et les fenêtres transparaissent, flous et éclaircis.
            // Seule la bande de l'encoche reste noire, pour la rejoindre sans couture, puis s'efface vite.
            let band = model.notch.height / max(model.islandSize.height, 1)
            ZStack(alignment: .top) {
                LiquidGlassBackground(shape: shape)
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: band * 0.75),
                        .init(color: .black.opacity(0), location: min(1, band * 1.5)),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .clipShape(shape)
            }
        case .light:
            ZStack(alignment: .top) {
                shape.fill(Color(white: 0.97))
                LinearGradient(
                    colors: [.black, .black, Color(white: 0.97).opacity(0)], startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: min(1, model.notch.height * 1.6 / max(model.islandSize.height, 1)))
                )
                .clipShape(shape)
            }
        case .dark:
            EmptyView()
        }
    }

    /// Le contenu de l'île ouverte arrive un peu après la forme, en fondu avec un léger zoom (transformation
    /// sur la carte graphique, sans nouvelle mise en page), et repart vite pour ne pas déborder pendant la fermeture.
    /// Le contenu sort du flou en grandissant depuis l'encoche, juste derrière la forme ; à la fermeture,
    /// il rétrécit et se brouille plus vite que la forme, qui l'avale.
    private static let openTransition = AnyTransition.asymmetric(
        insertion: AnyTransition(.blurReplace).combined(with: .scale(scale: 0.9, anchor: .top))
            .animation(.spring(duration: 0.42, bounce: 0.18).delay(0.06)),
        removal: AnyTransition(.blurReplace).combined(with: .scale(scale: 0.94, anchor: .top))
            .animation(.easeIn(duration: 0.14)))

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .idle:
            Color.clear
        case .compact:
            if let toast = model.toast {
                ToastView(toast: toast, notchWidth: model.notch.width)
                    .frame(height: model.notch.height)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if let hud = model.levelHUD {
                CompactLevelView(hud: hud, notchWidth: model.notch.width, notchHeight: model.notch.height)
                    .transition(.opacity)
            } else if Prefs.callControls, model.callDevices.showsMutedInCompact {
                CompactMutedView(notchWidth: model.notch.width)
                    .frame(height: model.notch.height)
                    .transition(.opacity)
            } else if let np = model.nowPlaying {
                VStack(spacing: 0) {
                    CompactPlayerView(nowPlaying: np, notchWidth: model.notch.width)
                        .frame(height: model.notch.height)
                    if model.showsCompactLyrics, let lyrics = model.lyrics {
                        CompactLyricsLine(lyrics: lyrics, nowPlaying: np)
                            .frame(height: Layout.lyricLine - 4)
                            .padding(.horizontal, 14)
                            .transition(.opacity)
                    }
                }
                .transition(.opacity)
            }
        case .prompter:
            PrompterView()
                .padding(.top, model.notch.height + 2)
                .transition(Self.openTransition)
        case .expanded:
            WideExpandedView()
                .transition(Self.openTransition)
        }
    }
}
