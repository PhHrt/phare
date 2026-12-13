#!/bin/zsh
# Copie les fixtures du contrat de l'API (v1) depuis le dépôt voisin « portal », qui définit le contrat, vers
# Tests/LighthouseCoreTests/Fixtures/. Lecture seule côté voisin ; refuse de continuer si le dossier manque ou si
# une fixture n'est pas du JSON valide. Usage : scripts/sync-contrat.sh [version]   (défaut : v1)
set -e
cd "$(dirname "$0")/.."
VERSION="${1:-v1}"
SRC="../portal/portal/contrat/lh/$VERSION"
DEST="Tests/LighthouseCoreTests/Fixtures"
[[ -d "$SRC" ]] || { echo "Dossier du contrat introuvable : $SRC (le dépôt « portal » doit être à côté de celui-ci)"; exit 1; }
FILES=("$SRC"/*.json(N))
(( ${#FILES} > 0 )) || { echo "Aucune fixture dans $SRC"; exit 1; }
for f in $FILES; do
  python3 -I -c "import json,sys; json.load(open(sys.argv[1]))" "$f" || { echo "JSON invalide : $f"; exit 1; }
done
mkdir -p "$DEST"
cp "$FILES[@]" "$DEST/"
echo "${#FILES} fixture(s) copiée(s) dans $DEST"
