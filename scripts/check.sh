#!/bin/zsh
# Vérification locale complète (la CI GitHub fait la même) : formatage, séparation Phare / Lighthouse, tests, build
# release et assemblage des deux apps.
# À lancer avant chaque commit / push. `--ios` construit aussi l'app iPhone Portal.
set -e
setopt pipefail
cd "$(dirname "$0")/.."
echo "== Formatage"
./scripts/format.sh --check || { echo "Formatage à corriger : scripts/format.sh"; exit 1; }
echo "== Séparation Phare / Lighthouse"
# Le socle ne connaît pas l'édition qui s'y greffe : aucun mot « Lighthouse » dans PhareCore, PhareUI, Phare.
if grep -rIil lighthouse Sources/PhareCore Sources/PhareUI Sources/Phare; then
  echo "Les fichiers ci-dessus citent Lighthouse : le socle ne doit connaître que le point d'extension générique."; exit 1
fi
echo "ok"
echo "== Tests (PhareCore, PortalKit, LighthouseCore)"
swift test 2>&1 | grep -E "✘|error:|Test run with" | sed 's/\x1b\[[0-9;]*m//g'
echo "== Build + app Phare"
./scripts/make-app.sh | tail -1
echo "== Build + app Lighthouse"
./scripts/make-app.sh --lighthouse | tail -1
if [[ "$1" == "--ios" ]]; then
  echo "== App iPhone (simulateur)"
  (cd PortalApp && xcodegen -q && xcodebuild -project IslandPortal.xcodeproj -scheme IslandPortal \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath ../.build/ios build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)")
fi
echo "== OK"
