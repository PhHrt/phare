import PhareCore
import SwiftUI

/// Île ouverte en largeur : l'état de part et d'autre de l'encoche, puis une page à la fois (Général en colonnes,
/// Claude, Fichiers, Sessions), et des points pour passer de l'une à l'autre (ou deux doigts sur le trackpad).
struct WideExpandedView: View {
    @Environment(IslandModel.self) private var model

    /// Changement de page : la nouvelle arrive du côté où l'on va, en glissant un peu et en fondu.
    private static let pageSpring = Animation.spring(response: 0.38, dampingFraction: 0.86)

    var body: some View {
        let page = model.currentPage
        let width = model.islandSize.width
        // Chaque côté de l'encoche a une largeur fixe : rien ne peut pousser l'île de travers.
        let wing = max(0, (width - 2 * Layout.wingInset - model.notch.width - 16) / 2)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 10) {
                    StatusDateWeather()
                    // Crayon : modifier la page Général directement dans l'île.
                    if case .general = page, !model.editingGeneral, model.onboarding == nil {
                        Button {
                            model.editingGeneral = true
                        } label: {
                            Image(systemName: "pencil").font(.system(size: 11, weight: .semibold)).foregroundStyle(
                                .secondary
                            )
                            .frame(width: 20, height: 20).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "Modifier le Général"))
                    }
                    // Micro et caméra à gauche : les deux côtés de l'encoche s'équilibrent, l'île rétrécit.
                    if Prefs.callControls {
                        HStack(spacing: 8) { CallButtons() }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.width
                } action: {
                    model.statusLeftWidth = $0
                }
                .frame(width: wing, alignment: .leading)
                Spacer(minLength: 0)
                StatusControls()
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        model.statusRightWidth = $0
                    }
                    .frame(width: wing, alignment: .trailing)
            }
            .padding(.horizontal, Layout.wingInset - Layout.wideInset)
            .frame(width: width - 2 * Layout.wideInset, height: model.notch.height)
            // La barre du haut est toujours sur la bande noire de l'encoche, même en thème clair : texte clair.
            .environment(\.colorScheme, .dark)

            if model.editingGeneral {
                GeneralEditor()
                    .padding(.top, Layout.wideTop)
                    .frame(
                        width: width - 2 * Layout.wideInset, height: Layout.wideTop + Layout.generalEditor,
                        alignment: .top)
            } else if model.onboarding != nil {
                OnboardingView()
                    .padding(.top, Layout.wideTop)
                    .frame(
                        width: width - 2 * Layout.wideInset,
                        height: Layout.wideTop + model.onboardingHeight + Layout.pageDots,
                        alignment: .top)
            } else {
                VStack(spacing: 10) {
                    if model.shelfTargeted { ShelfDropZone() }
                    if model.textEntry == .inbox { QuickAddRow() }
                    if model.cameraPreviewOn { CameraPreviewBlock() }
                    ZStack(alignment: .topLeading) {
                        pageView(page)
                            .id(page)
                            .transition(pageTransition)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    // La page suit les doigts pendant le glisser, et pâlit un peu en s'éloignant.
                    .offset(x: model.pageDrag)
                    .opacity(1 - min(0.45, abs(model.pageDrag) / 420))
                }
                .padding(.top, Layout.wideTop)
                .frame(
                    width: width - 2 * Layout.wideInset, height: Layout.wideTop + model.widePageHeight, alignment: .top)

                if model.pages.count > 1, model.textEntry != .clipboard {
                    PageDots(pages: model.pages, current: page)
                        .frame(height: Layout.pageDots)
                }
            }
        }
        .padding(.horizontal, Layout.wideInset)
        .animation(Self.pageSpring, value: page)
    }

    private var pageTransition: AnyTransition {
        let d: CGFloat = model.pageStep >= 0 ? 1 : -1
        return .asymmetric(
            insertion: .offset(x: 48 * d).combined(with: .opacity),
            removal: .offset(x: -48 * d).combined(with: .opacity))
    }

    @ViewBuilder
    private func pageView(_ page: IslandPage) -> some View {
        if model.textEntry == .clipboard {
            ClipboardPanel()
        } else {
            switch page {
            case .general(let i):
                let columns = model.generalColumnPages
                VStack(alignment: .leading, spacing: 10) {
                    if i == 0, model.claudeInline, let request = model.pendingPermission {
                        InlineClaudeCard(request: request)
                            .transition(.opacity.combined(with: .offset(y: -6)))
                    }
                    if columns.indices.contains(i) {
                        GeneralPageView(slots: columns[i])
                    } else if !(i == 0 && model.claudeInline) {
                        NothingPlaying()
                    }
                }
            case .claude:
                if let request = model.pendingPermission {
                    ClaudePageView(request: request)
                }
            case .agents:
                VStack(spacing: 0) {
                    ForEach(model.agentSessions) { session in
                        Button {
                            model.jumpToSession(session)
                        } label: {
                            AgentActivityRow(activity: session.activity, agent: session.agent)
                                .frame(height: Layout.agentLine)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(
                            session.jump.placeLabel.isEmpty
                                ? String(localized: "Session \(session.agent.productName)")
                                : String(localized: "Revenir à la session (\(session.jump.placeLabel))"))
                    }
                }
            }
        }
    }
}

/// Points sous la page : un par page, celui de la page affichée plus marqué ; Claude en orange quand il attend.
struct PageDots: View {
    @Environment(IslandModel.self) private var model
    let pages: [IslandPage]
    let current: IslandPage

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pages, id: \.self) { page in
                Button {
                    model.showPage(page)
                } label: {
                    Capsule()
                        .fill(color(page))
                        .frame(width: page == current ? 16 : 6, height: 6)
                        .frame(width: page == current ? 26 : 16, height: Layout.pageDots)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(page.label)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: current)
    }

    private func color(_ page: IslandPage) -> Color {
        if page == .claude { return .orange.opacity(page == current ? 1 : 0.75) }
        return page == current ? .primary.opacity(0.9) : .primary.opacity(0.25)
    }
}

/// Page Général : les colonnes côte à côte, séparées d'un filet.
/// Deux colonnes peu remplies peuvent partager une place, l'une sous l'autre (empilement automatique).
struct GeneralPageView: View {
    @Environment(IslandModel.self) private var model
    let slots: [GeneralLayout.Slot]
    /// Chaque colonne garde son identité d'une disposition à l'autre : quand deux colonnes s'empilent ou se
    /// séparent, elles glissent à leur nouvelle place au lieu d'apparaître d'un coup.
    @Namespace private var space

    var body: some View {
        GeometryReader { geo in
            let scale = Self.scale(for: slots, available: geo.size.width)
            HStack(alignment: .top, spacing: 0) {
                // Peu de contenu dans une île à sa largeur minimale : les colonnes se centrent au lieu de laisser
                // un vide à droite.
                Spacer(minLength: 0)
                ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                    if index > 0 {
                        Rectangle().fill(.primary.opacity(0.08)).frame(width: 0.5)
                            .padding(.horizontal, IslandPages.columnSpacing / 2)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(slot.columns.enumerated()), id: \.element.id) { row, column in
                            if row > 0 {
                                Rectangle().fill(.primary.opacity(0.08)).frame(height: 0.5)
                                    .padding(.vertical, (GeneralLayout.stackGap - 0.5) / 2)
                            }
                            GeneralColumnView(column: column)
                                .onGeometryChange(for: CGSize.self) {
                                    $0.size
                                } action: { size in
                                    if model.layoutDemo != nil { model.measuredColumns[column.kind] = size }
                                }
                                .matchedGeometryEffect(id: column.id, in: space)
                        }
                    }
                    .frame(width: slot.points * scale, alignment: .topLeading)
                }
                Spacer(minLength: 0)
            }
            .animation(.spring(duration: 0.45, bounce: 0.12), value: slots.map(\.id))
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Largeurs calculées ici plutôt que laissées à SwiftUI, qui laissait déborder la dernière colonne.
    /// L'île prend la largeur de ses colonnes : elles ne s'étirent pas, et ne se resserrent ensemble que si
    /// la page dépasse la largeur maximale de l'île.
    static func scale(for slots: [GeneralLayout.Slot], available: CGFloat) -> CGFloat {
        let total = slots.reduce(0) { $0 + $1.points }
        guard total > 0 else { return 1 }
        let gaps = CGFloat(max(0, slots.count - 1)) * (IslandPages.columnSpacing + 0.5)
        return min(1, max(0, available - gaps) / total)
    }
}

struct GeneralColumnView: View {
    @Environment(IslandModel.self) private var model
    @AppStorage(Prefs.Key.shortcuts) private var shortcutsStored = ""
    let column: GeneralLayout.Column

    var body: some View {
        switch column.kind {
        case .music:
            if let np = model.nowPlaying {
                MusicColumn(nowPlaying: np)
                    // Cadre publié pour le geste : glisser ici change de morceau, ailleurs de page.
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .global)
                    } action: {
                        model.musicFrame = $0
                    }
                    .onDisappear { model.musicFrame = .zero }
            }
        case .sessions:
            titled {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.agentSessions.prefix(IslandPages.sessionsInColumn)) { session in
                        Button {
                            model.jumpToSession(session)
                        } label: {
                            AgentActivityRow(activity: session.activity, agent: session.agent, compact: true)
                                .frame(height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(AgentActivityRow.help(for: session))
                    }
                }
            }
        case .today:
            titled { TodayColumn(column: column) }
        case .reminders:
            titled {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.agendaTasks.prefix(3)) { AgendaTaskRow(task: $0) }
                    if model.agendaTasks.count > 3 {
                        Text(
                            model.agendaTasks.count == 4
                                ? String(localized: "et 1 autre")
                                : String(localized: "et \(model.agendaTasks.count - 3) autres")
                        )
                        .font(.system(size: 11)).foregroundStyle(.tertiary).padding(.leading, 26)
                    }
                }
            }
        case .shortcuts:
            titled {
                VStack(spacing: 5) {
                    ForEach(IslandShortcuts.parse(shortcutsStored).prefix(3), id: \.self) { name in
                        ShortcutButton(name: name, state: model.shortcutStates[name]) { model.runShortcut(name) }
                            .frame(height: 24)
                    }
                }
            }
        case .mac:
            titled { MacColumn(column: column) }
        case .shelf:
            titled { ShelfColumn() }
        case .clipboard:
            titled { ClipboardColumn() }
        }
    }

    private func titled<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            // Secondaire plutôt que tertiaire : sur le verre, un gris plus pâle se perdait dans le fond.
            Text(column.kind.title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }
}

/// Bouton de verre teinté (Autoriser, Accepter) dessiné à la main : l'île ne prend jamais le focus, et macOS
/// éteint alors la teinte des boutons « prominent » standard.
struct TintedGlassButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 28)
            .glassEffect(
                .regular.tint(tint.opacity(configuration.isPressed ? 0.55 : 0.75)).interactive(), in: Capsule()
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}
