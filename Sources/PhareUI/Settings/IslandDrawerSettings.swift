import Combine
import PhareCore
import SwiftUI

/// Onglet « Île et tiroir » : où vit chaque fonction, quelles pages le tiroir montre, et les cartes de l'Aperçu.
/// Écrit le même `DrawerSetup` que le mode édition du tiroir ; « Masqué » est l'interrupteur de la fonction.
struct IslandDrawerSettings: View {
    @Environment(IslandModel.self) private var island
    @State private var confirmReset = false
    /// Les interrupteurs vivent dans les préférences : on relit la vue quand elles changent.
    @State private var tick = 0

    var body: some View {
        let _ = tick
        Form {
            placementSection
            pagesSection
            cardsSection
            Section {
                Button("Revenir aux réglages par défaut", role: .destructive) { confirmReset = true }
                Text("Une question d'un agent ouvre toujours l'île, où que vive la fonction.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)
        ) { _ in tick += 1 }
        .alert("Revenir aux réglages par défaut ?", isPresented: $confirmReset) {
            Button("Rétablir", role: .destructive) { island.drawerSetup = .standard }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(
                "Les emplacements des fonctions, les pages du tiroir et les cartes de l'Aperçu reprennent leur état d'origine. Les interrupteurs et la disposition des colonnes de l'île ne changent pas."
            )
        }
    }

    // MARK: Où vit chaque fonction

    private var placementSection: some View {
        Section("Où vit chaque fonction") {
            ForEach(Feature.allCases, id: \.self) { feature in
                LabeledContent(feature.label) {
                    FeatureChoicePicker(
                        allowed: FeatureChoice.allowed(for: feature),
                        selection: FeatureChoice.current(
                            placement: island.drawerSetup.placement(of: feature),
                            enabled: FeatureSwitch.isEnabled(feature))
                    ) { apply($0, to: feature) }
                }
            }
        }
    }

    /// Masqué éteint l'interrupteur ; Île ou Tiroir l'allume et déplace la fonction.
    private func apply(_ choice: FeatureChoice, to feature: Feature) {
        guard let placement = choice.placement else {
            FeatureSwitch.setEnabled(false, for: feature)
            return
        }
        FeatureSwitch.setEnabled(true, for: feature)
        island.setPlacement(placement, for: feature)
    }

    // MARK: Pages du tiroir

    private var pagesSection: some View {
        Section("Pages du tiroir") {
            ForEach(island.drawerSetup.pages, id: \.id) { page in
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                    Text(DrawerPage(id: page.id)?.title ?? page.id.rawValue)
                    if page.id == .overview {
                        Text("modulable").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { page.enabled },
                            set: { island.drawerSetup.setPage(page.id, enabled: $0) })
                    )
                    .labelsHidden()
                }
                .contentShape(Rectangle())
                .reorderable(id: page.id.rawValue) { raw in
                    island.drawerSetup.movePage(DrawerPageID(rawValue: raw), before: page.id)
                }
            }
            if island.drawerSetup.hasNoPage {
                Text("Aucune page : le tiroir est désactivé").font(.caption).foregroundStyle(.orange)
            }
            Text("Glisse une page pour changer l'ordre.").font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Cartes de l'Aperçu

    private var cardsSection: some View {
        let cards = island.drawerSetup.visibleOverviewCards(isEnabled: FeatureSwitch.isEnabled)
        let addable = island.drawerSetup.availableCardsToAdd(isEnabled: FeatureSwitch.isEnabled)
        return Section("Cartes de l'Aperçu") {
            ForEach(cards, id: \.kind) { card in
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                    Label(card.kind.label, systemImage: card.kind.symbol)
                    Spacer()
                    if CardCatalog.allowedSizes(of: card.kind).count > 1 {
                        Button {
                            island.drawerSetup.toggleSize(of: card.kind)
                        } label: {
                            (card.size == .wide ? Text("Large") : Text("Petite"))
                                .font(.caption)
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(.primary.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("Changer la taille")
                    }
                    Button {
                        island.drawerSetup.removeCard(card.kind)
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Retirer de la page")
                    .accessibilityLabel("Retirer de la page")
                }
                .contentShape(Rectangle())
                .reorderable(id: card.kind.rawValue) { raw in
                    guard let kind = DrawerCardKind(rawValue: raw) else { return }
                    island.drawerSetup.moveCard(kind, before: card.kind)
                }
            }
            Menu {
                ForEach(addable, id: \.self) { kind in
                    Button {
                        island.drawerSetup.addCard(kind)
                    } label: {
                        Label(kind.label, systemImage: kind.symbol)
                    }
                }
            } label: {
                Label("Ajouter une carte", systemImage: "plus")
            }
            .disabled(addable.isEmpty)
            Text("Glisse une carte pour changer l'ordre. Seules les cartes des fonctions du tiroir sont proposées.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Sélecteur à trois segments (Île, Tiroir, Masqué) : ceux qu'une fonction ne permet pas sont grisés.
private struct FeatureChoicePicker: View {
    let allowed: [FeatureChoice]
    let selection: FeatureChoice
    let onSelect: (FeatureChoice) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(FeatureChoice.allCases, id: \.self) { choice in
                let enabled = allowed.contains(choice)
                let on = choice == selection
                Button {
                    onSelect(choice)
                } label: {
                    Text(choice.label)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .frame(width: 64, height: 22)
                        .foregroundStyle(on ? Color.primary : Color.secondary)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(on ? Color.primary.opacity(0.16) : .clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.35)
            }
        }
        .padding(2)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
