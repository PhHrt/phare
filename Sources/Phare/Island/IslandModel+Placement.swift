import PhareCore

extension IslandModel {
    /// La fonction vit dans l'île (son interrupteur n'est pas regardé ici : c'est l'affaire de `FeatureSwitch`).
    func isPlaced(_ feature: Feature, in placement: Placement) -> Bool {
        drawerSetup.placement(of: feature) == placement
    }

    /// La fonction est dans l'île et son interrupteur est allumé.
    func isShownInIsland(_ feature: Feature) -> Bool {
        isPlaced(feature, in: .island) && FeatureSwitch.isEnabled(feature)
    }

    /// La fonction est dans le tiroir et son interrupteur est allumé.
    func isShownInDrawer(_ feature: Feature) -> Bool {
        isPlaced(feature, in: .drawer) && FeatureSwitch.isEnabled(feature)
    }

    /// La section de la Bibliothèque se montre (pas remplacée par sa carte dans l'Aperçu).
    func isShownInLibrary(_ feature: Feature) -> Bool {
        drawerSetup.libraryShows(feature, isEnabled: FeatureSwitch.isEnabled)
    }

    /// Déplace une fonction. Arrivée dans l'île : ses colonnes absentes s'ajoutent à la fin de la dernière page ;
    /// départ : les colonnes restent dans la disposition (elles sont seulement cachées), pour le retour.
    func setPlacement(_ placement: Placement, for feature: Feature) {
        var setup = drawerSetup
        guard setup.setPlacement(placement, for: feature) else { return }
        drawerSetup = setup
        if placement == .island {
            var layout = generalLayout
            layout.addColumns(for: feature)
            generalLayout = layout
        }
    }
}
