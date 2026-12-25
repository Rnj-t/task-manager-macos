#!/bin/bash
# Compile l'app et prépare « dist/Task Manager.app ».
# ESSAIS=oui : prépare « dist/essais/Task Manager.app », avec les vérifications automatiques. Elle ne se publie pas.
set -euo pipefail
cd "$(dirname "$0")"

options=(-c release --arch arm64)
app="dist/Task Manager.app"
if [ "${ESSAIS:-}" = oui ]; then
  options+=(--scratch-path .build/essais -Xswiftc -DESSAIS)
  app="dist/essais/Task Manager.app"
fi
swift build "${options[@]}" --product TaskManager
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build "${options[@]}" --show-bin-path)/TaskManager" "$app/Contents/MacOS/"
# L'app publiée ne doit contenir aucune vérification : elles agissent sur les fenêtres et l'écran.
contient=non
if grep -aqE -e '--verifier-actions|/usr/sbin/screencapture' "$app/Contents/MacOS/TaskManager"; then contient=oui; fi
if [ "$contient" != "$([ "${ESSAIS:-}" = oui ] && echo oui || echo non)" ]; then
  echo "Vérifications automatiques dans l'app : $contient, ce n'est pas ce qui est attendu." >&2
  exit 1
fi
cp Ressources/Info.plist "$app/Contents/"
# Le numéro de compilation distingue deux versions qui portent le même nom.
plutil -replace CFBundleVersion -string "${NUMERO:-1}" "$app/Contents/Info.plist"
cp Ressources/Assets.car Ressources/remplacer.sh Ressources/desinstaller.sh "$app/Contents/Resources/"
# L'app dessine elle-même son icône. Assets.car y ajoute les versions sombre et teintée (Outils/icone.sh).
icones="$(mktemp -d)/Icone.iconset"
"$app/Contents/MacOS/TaskManager" --icone "$icones"
iconutil -c icns "$icones" -o "$app/Contents/Resources/Icone.icns"

# SIGNATURE : empreinte SHA-1 du certificat à utiliser. Sans elle, l'app ne se met pas à jour seule.
# La règle est écrite en clair : macOS rattache les autorisations à cet identifiant et à ce certificat.
if [ -n "${SIGNATURE:-}" ]; then
  codesign --force --options runtime --sign "$SIGNATURE" --identifier local.task-manager \
    -r="designated => identifier \"local.task-manager\" and certificate leaf = H\"$SIGNATURE\"" "$app"
  codesign --verify --strict -R="identifier \"local.task-manager\" and certificate leaf = H\"$SIGNATURE\"" "$app"
else
  codesign --force --options runtime --sign - "$app"
  echo "Sans certificat : les autorisations macOS seront à redonner à chaque compilation."
fi
echo "Prêt : $app"
