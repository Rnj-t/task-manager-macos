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
# Copie l'app compilée sous un autre numéro. Avec « casse », elle s'arrête dès le lancement. Avec « essais », c'est l'app d'essai.
preparer() {
  local copie="$essai/$1/Task Manager.app"
  mkdir "$essai/$1"
  if [ "${2:-}" = essais ]; then ditto "dist/essais/Task Manager.app" "$copie"; else ditto "dist/Task Manager.app" "$copie"; fi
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
# Ferme l'app, puis lance le script comme elle le fait (Updater.swift).
remplacer() {
  local pid
  pid=$(processus)
  kill -TERM "$pid"
  bash -c "$(cat "$app/Contents/Resources/remplacer.sh")" remplacer.sh "$pid" "$app" "$essai/$1/Task Manager.app" "$dossier" "$1" "${avant#*=> }"
}
# Une app complète, bien signée, du numéro attendu.
en_place() {
  [ "$(numero)" = "$1" ]
  codesign --verify --strict -R="${avant#*=> }" "$app"
}
# Remplace une commande du script par une autre, pour le couper net à cet endroit, comme une panne de courant.
fausse() {
  mkdir -p "$essai/faux-$1"
  printf '#!/bin/bash\n%s\n' "$2" > "$essai/faux-$1/$1"
  chmod +x "$essai/faux-$1/$1"
}

# L'essai précédent peut avoir laissé l'app ouverte.
pkill -f "^$app/Contents/MacOS/TaskManager" || true
sleep 1
rm -rf "$app"
preparer 1001; preparer 1002; preparer 1003 casse; preparer 1004; preparer 1005; preparer 1006; preparer 1007 essais; preparer 1008
# Modifiée après sa signature.
echo "ajout" >> "$essai/1004/Task Manager.app/Contents/Resources/desinstaller.sh"
chantier="/Applications/.Task Manager en cours"
journal="$HOME/Library/Logs/Task Manager.log"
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
[ ! -e "$chantier" ]
if grep -q "échange en deux temps" "$journal"; then echo "L'échange direct n'a pas marché." >&2; exit 1; fi
[ "$(defaults read local.task-manager autorisationsRenouvelees)" = 1 ]
echo "Mise à jour réussie, données conservées"

if remplacer 1003; then echo "La version cassée aurait dû être refusée." >&2; exit 1; fi
sleep 3
[ "$(numero)" = 1002 ]
[ "$(cat "$dossier/refusee")" = 1003 ]
processus
en_place 1002
[ ! -e "$chantier" ]
echo "Retour arrière réussi"

if remplacer 1004; then echo "La version modifiée aurait dû être refusée." >&2; exit 1; fi
sleep 3
en_place 1002
[ "$(cat "$dossier/refusee")" = 1004 ]
processus
echo "Version modifiée refusée"

# Coupé pendant la copie : l'ancienne app est intacte.
fausse ditto '/usr/bin/ditto "$1/Contents/MacOS" "$2/Contents/MacOS"; kill -KILL "$PPID"'
if PATH="$essai/faux-ditto:$PATH" remplacer 1005; then echo "Le script aurait dû être coupé." >&2; exit 1; fi
[ -e "$chantier" ]
en_place 1002
open "$app"; sleep 4
# Coupé juste après l'échange : la nouvelle est déjà complète. Les restes de la coupure précédente ne gênent pas.
fausse open 'kill -KILL "$PPID"'
if PATH="$essai/faux-open:$PATH" remplacer 1005; then echo "Le script aurait dû être coupé." >&2; exit 1; fi
en_place 1005
open "$app"; sleep 4
processus
echo "Coupures sans perte de l'app"

# Sans l'échange direct, le remplacement réussit aussi.
fausse osascript 'exit 1'
PATH="$essai/faux-osascript:$PATH" remplacer 1006
en_place 1006
grep -q "échange en deux temps" "$journal"
[ ! -e "$chantier" ]
echo "Échange en deux temps réussi"
kill -TERM "$(processus)"

# Cette fois, l'app lance elle-même le script, puis se ferme (Updater.swift).
sleep 2
rm -rf "$app"
ditto "$essai/1007/Task Manager.app" "$app"
rm -f "$dossier/refusee"
open "$app" --args --essayer-remplacement "$essai/1008/Task Manager.app" "$dossier" 1008
fini=non
for _ in $(seq 60); do
  # Sans l'accent : macOS le décompose quand l'app transmet le script.
  if grep -q "version 1008 install" "$journal"; then fini=oui; break; fi
  sleep 1
done
if [ "$fini" != oui ]; then echo "L'app ne s'est pas remplacée." >&2; tail -n 20 "$journal" >&2; exit 1; fi
en_place 1008
processus
[ ! -e "$dossier/refusee" ]
[ ! -e "$chantier" ]
echo "L'app se remplace elle-même"
kill -TERM "$(processus)"
