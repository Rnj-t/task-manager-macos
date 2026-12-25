#!/bin/bash
# Essaie le remplacement de l'app par elle-même, sur la machine de GitHub seulement : il écrit dans /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${GITHUB_ACTIONS:-}" != true ]; then echo "À lancer sur GitHub seulement." >&2; exit 1; fi
app="/Applications/Task Manager.app"
essai=$(mktemp -d)
dossier="$essai/mises-a-jour"
mkdir "$dossier"
exigence() { codesign -d -r- "$app" 2>/dev/null; }
numero() { plutil -extract CFBundleVersion raw "$app/Contents/Info.plist"; }
processus() { pgrep -f "^$app/Contents/MacOS/TaskManager"; }
# Copie l'app compilée sous un autre numéro. Avec « casse », elle s'arrête dès le lancement.
preparer() {
  local copie="$essai/$1/Task Manager.app"
  mkdir "$essai/$1"
  ditto "dist/Task Manager.app" "$copie"
  plutil -replace CFBundleVersion -string "$1" "$copie/Contents/Info.plist"
  if [ "${2:-}" = casse ]; then cp /usr/bin/false "$copie/Contents/MacOS/TaskManager"; fi
  Outils/signer.sh "$copie"
}
# Copie signée comme avant la 0.9.1, sous le nom de version donné.
ancienne() {
  local copie="$essai/version-$1/Task Manager.app"
  mkdir "$essai/version-$1"
  ditto "dist/Task Manager.app" "$copie"
  plutil -replace CFBundleShortVersionString -string "$1" "$copie/Contents/Info.plist"
  codesign --force --options runtime --sign "$SIGNATURE" --identifier local.task-manager -r="designated => $avant091" "$copie"
}
remplacer() {
  local pid
  pid=$(processus)
  kill -TERM "$pid"
  Ressources/remplacer.sh "$pid" "$app" "$essai/$1/Task Manager.app" "$dossier" "$1"
}

# L'essai précédent peut avoir laissé l'app ouverte.
pkill -f "^$app/Contents/MacOS/TaskManager" || true
sleep 1
rm -rf "$app"
preparer 1001; preparer 1002; preparer 1003 casse
ditto "$essai/1001/Task Manager.app" "$app"
avant=$(exigence)
grep -q 'certificate' <<< "$avant"

# Les apps d'avant la 0.9.1 acceptent celle-ci. Elle ne reconnaît que les versions 0.9.1 et suivantes.
avant091="identifier \"local.task-manager\" and certificate leaf = H\"$SIGNATURE\""
codesign --verify --strict -R="$avant091" "$app"
ancienne 0.9.0; ancienne 0.10.0
if codesign --verify --strict -R="${avant#*=> }" "$essai/version-0.9.0/Task Manager.app"; then
  echo "La 0.9.0 aurait dû être refusée." >&2; exit 1
fi
codesign --verify --strict -R="${avant#*=> }" "$essai/version-0.10.0/Task Manager.app"
echo "Exigence de version respectée"

# Seul le remplacement est essayé ici : l'app ne doit pas aller chercher une version publiée.
defaults write local.task-manager majAuto -bool false
defaults write local.task-manager taille -int 125
open "$app"; sleep 4

donnees="$HOME/Library/Application Support/Task Manager"
mkdir -p "$donnees"
echo "avant la mise à jour" > "$donnees/temoin-essai"
remplacer 1002
[ "$(numero)" = 1002 ]
# Même identité : macOS garde les autorisations, et la prochaine mise à jour sera acceptée.
[ "$(exigence)" = "$avant" ]
codesign --verify --strict -R="${avant#*=> }" "$app"
processus
grep -q "avant la mise à jour" "$donnees/temoin-essai"
[ "$(defaults read local.task-manager taille)" = 125 ]
[ ! -e "$dossier/refusee" ]
[ "$(defaults read local.task-manager autorisationsRenouvelees)" = 1 ]
echo "Mise à jour réussie, données conservées"

if remplacer 1003; then echo "La version cassée aurait dû être refusée." >&2; exit 1; fi
sleep 3
[ "$(numero)" = 1002 ]
[ "$(cat "$dossier/refusee")" = 1003 ]
processus
echo "Retour arrière réussi"
kill -TERM "$(processus)"
