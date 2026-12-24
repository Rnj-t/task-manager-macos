#!/bin/bash
# Compile Ressources/Icone.icon en Ressources/Assets.car. À relancer seulement si l'icône change. Demande Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
sortie="$(mktemp -d)"
xcrun actool Ressources/Icone.icon --compile "$sortie" --output-format human-readable-text --notices --warnings --errors \
  --output-partial-info-plist "$sortie/partiel.plist" --app-icon Icone --include-all-app-icons \
  --enable-on-demand-resources NO --development-region fr --target-device mac --minimum-deployment-target 27.0 --platform macosx
cp "$sortie/Assets.car" Ressources/Assets.car
rm -rf "$sortie"
