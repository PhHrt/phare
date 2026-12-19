# Phare — guide de développement

Pour la présentation et l'installation, voir le [README](../README.md).

## Construire et lancer

```bash
scripts/check.sh [--ios]           # vérification complète avant commit : formatage + tests + build + app (+ app iPhone)
scripts/format.sh                  # met le code en forme (.swift-format)
scripts/make-app.sh --install      # build + installe dans /Applications et relance (usage quotidien)
scripts/make-app.sh --run          # build + relance depuis build/ (développement)
scripts/make-app.sh --lighthouse [--run | --install]   # l'autre édition : build/Lighthouse.app (voir « Lighthouse »)
scripts/sync-contrat.sh            # copie les fixtures du contrat de l'API de Portal (dépôt voisin « portal »)
scripts/phare-debug.sh toggle     # ouvre / ferme l'île sans la souris
scripts/phare-debug.sh login-on   # active le lancement à l'ouverture de session (login-off pour couper)
scripts/phare-debug.sh toast      # simule un toast de branchement
scripts/phare-debug.sh headphones # rejoue l'annonce de la sortie audio courante
scripts/phare-debug.sh lock-preview         # aperçu 5 s de la carte d'écran verrouillé
scripts/phare-debug.sh "eq:com.apple.Music:Basses"  # active l'EQ d'une app (eq-off:<id> pour couper)
```

L'app est signée avec l'identité « Apple Development » du trousseau si elle existe, pour que macOS garde
les autorisations (audio système, Bluetooth) entre deux builds. L'EQ demande « Enregistrement audio système ».

`scripts/check.sh` vérifie le formatage, lance les tests et le build en local. Le workflow `.github/workflows/ci.yml`
fait la même chose à chaque push et pull request. `scripts/format.sh` met le code en forme.

Debug : `touch ~/Library/Logs/Phare.log` active un petit journal (raisons de fermeture, etc.).

## Distribuer un DMG

`scripts/make-dmg.sh` produit `build/Phare-<version>.dmg` : app universelle (Apple Silicon + Intel, macOS 26+),
raccourci vers Applications et notice `Resources/Installation.txt`. L'app est signée « Apple Development » mais pas
notarisée : au premier lancement, Réglages Système → Confidentialité et sécurité → « Ouvrir quand même ».
Les commandes de debug y sont inactives (`defaults write io.github.phhrt.phare debugCommands -bool YES` pour les activer).

Sans encoche (écran externe, MacBook fermé), l'île se place sur l'écran principal et reste invisible au repos ;
elle apparaît pour une activité ou au survol du haut de l'écran. Test sur un MacBook :
`defaults write io.github.phhrt.phare simulateNoNotch -bool YES` puis relancer Phare.

## Portal (iPhone ↔ Mac)

- App iPhone dans `PortalApp/` : `cd PortalApp && xcodegen && open IslandPortal.xcodeproj`. Pour l'installer sur
  ton iPhone, choisis ton équipe dans Signing & Capabilities (un compte gratuit expire au bout de 7 jours).
- Appairage : Phare → Réglages → Portal, scanner le QR code (ou coller le lien sur simulateur).
- Réseau local uniquement, TLS avec la clé du QR code : sur le Mac dans
  `~/Library/Application Support/Phare/portal/appairage` (0600, dossier 0700, commun à Phare et Lighthouse ; reprise
  une fois du trousseau le 17/12), sur l'iPhone dans son trousseau.
- Du Mac vers l'iPhone : le Mac met les envois en attente (`~/Library/Application Support/Phare/portal/outbox/`),
  l'app Portal les récupère à son ouverture (message `fetch`, accusé de réception par envoi). Les fichiers arrivent
  dans Fichiers > Sur mon iPhone > Portal > Reçus du Mac ; le texte est copié. Debug : `phare-debug.sh "phone-send:<chemin>"`.
- Test sans iPhone : `swift run -c release portal-send "<lien>" <port> <fichier>` (port : `phare-debug.sh portal-info`).
- Simulateur : `xcrun simctl launch booted dev.island.portal -pairLink "<lien>" -autoSendText "…"`.
- **Renouvellement automatique** (profil gratuit de 7 jours) : `scripts/install-refresh.sh` installe une tâche
  launchd (12 h 15 et 20 h 15) qui lance `scripts/refresh-iphone.sh`. Elle ne fait rien tant qu'il reste plus de
  3 jours, sinon reconstruit et réinstalle l'app (câble ou même Wi-Fi). Config locale non versionnée :
  `scripts/refresh-iphone.local.env` (`DEVICE_ID`, `TEAM_ID`). Journal : `~/Library/Logs/Phare-refresh.log`.
  Retirer la tâche : `scripts/install-refresh.sh --remove`.

## Lighthouse (autre édition de la même app)

Lighthouse est Phare avec des pages de plus dans le tiroir (Calendrier, À caser, Échéances, Courrier), lues sur l'API locale
de Portal (`127.0.0.1:8765`, lecture seule), et la palette « Faisceau ». Une seule base de code, deux apps :

```
PhareCore ← PhareUI ← Phare          (édition classique : le point d'entrée seulement)
PhareCore ← LighthouseCore           (logique pure : contrat, fraîcheur, choix et hauteurs des cartes)
LighthouseCore + PhareUI ← LighthouseKit ← Lighthouse    (client, jeton, pages, réglages ; point d'entrée)
```

- **Usage** : le socle émet `PhareHost.onDrawerEvent` (ouverture du tiroir ; page restée affichée ≥ 1 s, sans l'édition de l'Aperçu
  ni les captures de débogage). Lighthouse le relaie à Portal (`POST /api/lh/usage`, nombres seulement : « ouverture » ou
  l'id d'une page de la liste fermée), seulement si `GET /api/lh/etat` annonce la capacité `usage`.
- **Sens unique** : Lighthouse dépend de Phare, jamais l'inverse. `scripts/check.sh` échoue si un fichier de `PhareCore`,
  `PhareUI` ou `Phare` contient le mot « Lighthouse ». Phare ne connaît que le point d'extension générique :
  `DrawerPageSource` (une page du tiroir ajoutée par une édition), `PhareTheme` (palette) et `PhareHost.configuration`,
  posés au lancement avant `PhareApp.main()`. Phare classique n'injecte rien.
- **Une seule édition à la fois** : chaque app annonce son démarrage par une notification distribuée ; celle qui doit
  céder la place s'arrête (noms lus dans l'Info.plist : `PharePostsLaunchNotification`, `PhareYieldsToBundleID`,
  `PhareYieldsToNotification`).
- **Contrat** : défini par le dépôt `portal` (`portal/contrat/lh/v1/`) ; `scripts/sync-contrat.sh` en copie les fixtures
  dans `Tests/LighthouseCoreTests/Fixtures/` (elles ne contiennent que des données inventées).
- **Appairage** : onglet de réglages « Lighthouse », code à 8 caractères donné par l'admin de Portal, échangé par
  `POST /api/lh/appairer` contre un jeton gardé dans `~/Library/Application Support/io.github.phhrt.lighthouse/jeton` (0600, dossier 0700 ; repris une fois du trousseau pour un appairage antérieur au 16/12).
- **Gestes sur les tâches** (capacité `taches`, tiroir vivant) : rond à gauche des échéances et des tâches de mails (clic = `terminer`,
  rempli tout de suite), clic droit = `demain` / `pas_pertinent` (tâches de mails), `POST /api/lh/geste` avec `id_tache`, message
  et ↶ en tête de la page courante. Cliquer une ligne ouvre le mail (`message://` seulement) ou le rappel
  (`x-apple-reminderkit://`, repli sur l'app Rappels) : décision pure dans `LHItemOpening`, sans la capacité aussi. La carte « À faire »
  de l'Aperçu mène aux Échéances par `PhareHost.showDrawerPage`, autre point d'extension générique du socle.
- **Sobriété** : une requête à l'ouverture du tiroir (`If-None-Match`), puis une par minute tant qu'il est ouvert ;
  fermé, ni requête ni minuterie. La dernière photo reste en mémoire seulement.
- **Debug** : `defaults write io.github.phhrt.lighthouse debugCommands -bool YES`, puis
  `PHARE_APP_ID=io.github.phhrt.lighthouse scripts/phare-debug.sh drawer-open` et `drawer-page:calendrier`
  (`echeances`, `courrier`) ; `drawer-snapshot:<dossier absolu>` dessine chaque page du tiroir en PNG
  (`<n>-<page>.png` + `pages.txt`), sans capture d'écran ni autorisation (dossier vide : `~/Library/Caches/<bundle id>/drawer-snapshots`). Pour des captures sans Portal :
  `defaults write io.github.phhrt.lighthouse lighthouseDemoFile <chemin d'une fixture>` (dates avancées à aujourd'hui).

## Structure

```
Sources/
  Phare/                 point d'entrée de l'édition classique (`@main`, quelques lignes)
  PhareUI/               l'app Mac en bibliothèque (SwiftUI + AppKit) : tout sauf le point d'entrée
    App/                 lancement (PhareApp, AppDelegate), mises à jour Sparkle, raccourcis globaux, journal
    Island/              l'île : fenêtre d'encoche (IslandPanel), modèle observable (IslandModel et ses extensions),
                         vue racine, île large en pages (WideViews), éditeur du Général, barre du haut, toasts
    Drawer/              le tiroir au bord de l'écran : fenêtre, contrôleur, cartes, Bibliothèque
    Design/              verre (LiquidGlass), anneau de jauge, glyphe du phare
    Features/<fonction>/ une fonction = son fournisseur de données + ses vues + son extension d'IslandModel
      Music/             lecture en cours, paroles, sortie audio, égaliseur par app
      Agenda/            réunions, rappels, ajout rapide, météo, météo de vol
      Agents/            Claude Code, Codex, Gemini CLI : signaux des hooks, sessions, autorisations, quota
      System/            batterie, processeur/mémoire/réseau, volume et luminosité, Mac éveillé, micro et caméra
      Files/             étagère, presse-papiers, roue de conversion
      Portal/ Prompter/ Shortcuts/ LockScreen/ Onboarding/
    Settings/            fenêtre de réglages (Prefs, SettingsView et ses onglets)
    Debug/               commandes de debug (inactives par défaut), démo de mise en page
  LighthouseCore/        Lighthouse : logique pure (contrat v1, ETag, fraîcheur, cartes)   Tests/LighthouseCoreTests/
  LighthouseKit/         Lighthouse : client HTTP local, jeton, pages du tiroir, réglages
  Lighthouse/            point d'entrée de l'édition Lighthouse
  PhareCore/             logique pure, sans UI ni API système, testée par `swift test` ; mêmes dossiers par fonction
  PortalKit/             protocole et transport Portal (TLS-PSK, Bonjour), partagé avec l'app iPhone
  PortalSend/            outil `portal-send` (tester Portal sans iPhone)
Tests/PhareCoreTests/    tests de PhareCore, rangés comme lui
Tests/PortalKitTests/
PortalApp/               app iPhone Portal (projet xcodegen)
Helpers/nowplaying/      helper C chargé dans /usr/bin/perl pour lire MediaRemote
Resources/               Info.plist, icône, traductions (Localizable.xcstrings), notices d'installation
scripts/                 build, DMG, publication, debug, scripts des hooks d'agents
docs/                    site (GitHub Pages : index.html), notes de version, guides
```

Où mettre du nouveau code : la logique testable va dans `PhareCore/<fonction>/` (avec son test), le reste dans
`Phare/Features/<fonction>/`. Un fichier par type principal ; une vue qui ne sert qu'à une fonction reste dans son
dossier, un composant partagé va dans `Design/`.

## Conventions

- **Langue** : code (types, fonctions) en anglais, commentaires, messages de commit et textes de l'interface en
  français ; chaque texte visible passe par le catalogue `Resources/Localizable.xcstrings` (anglais à jour).
- **Formatage** : `swift format` avec `.swift-format` (4 espaces, 120 colonnes). `scripts/check.sh` vérifie,
  `scripts/format.sh` corrige.
- **Swift 6** : toutes les cibles en mode Swift 6 (concurrence vérifiée). Tout `nonisolated(unsafe)` ou
  `@unchecked Sendable` porte un commentaire qui explique pourquoi c'est sûr.
- **Sobriété** : pas d'animation répétée ni d'horloge rapide sur une valeur qui change souvent (une animation de
  0,4 s chaque seconde redessine presque en continu à 120 Hz). Mesurer avec `top -pid $(pgrep -x Phare)` avant et
  après un changement visible.
- **Branches** : une branche par sujet, `claude/<sujet>` ou `<sujet>`, fusionnée dans `main` par pull request
  (commit de fusion), puis supprimée.
- **Commits** : un commit par étape cohérente, titre court au présent qui dit ce qui change pour l'utilisateur ;
  les déplacements de fichiers dans un commit à part, sans autre changement, pour garder l'historique lisible.
- **Versions** : `CFBundleShortVersionString` dans `Resources/Info.plist` (MAJEUR.MINEUR.CORRECTIF), notes dans
  `docs/versions/<version>.md`, tag `v<version>` posé par `scripts/publish-release.sh` (voir [PUBLIER](PUBLIER.md)).
  Le numéro de build est le nombre de commits de `main`.

## Prototypes de faisabilité

Les prototypes du début (Now Playing, process tap, écran verrouillé) ont servi à valider les API ; ils ne sont
plus dans le dépôt mais restent dans l'historique git : `git show 4187e6a^:spikes/build.sh`.

| Prototype | Verdict (novembre 2026, macOS 27.2) |
| --- | --- |
| Now Playing | Go : accès direct bloqué ; via `/usr/bin/perl` + un helper MediaRemote → titre, artiste, pochette, durée, position. |
| Process tap | Go : capte une app, applique un gain, ressort en Bluetooth sans craquement (autorisation « Enregistrement audio système »). |
| Écran verrouillé | Go (API privée) : une fenêtre ordinaire est invisible ; un space SkyLight de niveau 400 est visible. |
