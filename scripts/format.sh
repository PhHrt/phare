#!/bin/zsh
# Met le code en forme selon .swift-format (swift format, livré avec Xcode). `--check` : vérifie seulement.
set -e
cd "$(dirname "$0")/.."
PATHS=(Sources Tests PortalApp/Sources Package.swift)
if [[ "$1" == "--check" ]]; then
  swift format lint --strict -r "${PATHS[@]}"
else
  swift format format -i -r "${PATHS[@]}"
fi
