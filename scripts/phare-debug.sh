#!/bin/zsh
# Commande de debug pour Phare : toggle (ouvre/ferme l'île), toast (simule un branchement), headphones (annonce la sortie audio courante).
# Nécessite `defaults write io.github.phhrt.phare debugCommands -bool YES` (désactivé par défaut pour la sécurité).
# Autre édition : PHARE_APP_ID=<identifiant de l'app> scripts/phare-debug.sh <commande>.
osascript -l JavaScript -e "ObjC.import('Foundation'); \$.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately('${PHARE_APP_ID:-io.github.phhrt.phare}.debug', '${1:-toggle}', \$(), true)"
