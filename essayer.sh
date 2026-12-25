#!/bin/bash
# Essaie l'app compilée par « ESSAIS=oui ./construire.sh » : fenêtres, écrans, actions, puis désinstallation. Sur la machine de GitHub seulement.
set -euo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "Réservé à GitHub Actions : ce script efface l'app installée." >&2; exit 1; }
cd "$(dirname "$0")"

APP="/Applications/Task Manager.app"
DONNEES="$HOME/Library/Application Support/Task Manager"
JOURNAL="$HOME/Library/Logs/Task Manager.log"
CAPTURES="$PWD/dist/captures"
mkdir -p "$CAPTURES"
# Plus légères, même après un échec.
trap 'for i in "$CAPTURES"/*.png; do [ ! -f "$i" ] || { sips -Z 1300 -s format jpeg -s formatOptions 75 "$i" --out "${i%.png}.jpg" >/dev/null; rm "$i"; }; done' EXIT

rm -rf "$APP"
ditto "dist/essais/Task Manager.app" "$APP"
codesign -d -r- "$APP"
# L'app essayée ne doit pas se remplacer par une version publiée.
defaults write local.task-manager majAuto -bool false

echo "== Vérification de l'app"
# Cette machine réduit la transparence d'origine : le verre y serait opaque.
defaults write com.apple.universalaccess reduceTransparency -bool false
defaults write com.apple.universalaccess reduceMotion -bool false
killall universalaccessd Dock || true
sleep 2
echo "un" > "$RUNNER_TEMP/Courses.txt"; echo "deux" > "$RUNNER_TEMP/Voyage.txt"
open -a TextEdit "$RUNNER_TEMP/Courses.txt"; sleep 3
open -a TextEdit "$RUNNER_TEMP/Voyage.txt"; sleep 2
open -a Calculator; sleep 2
open /Applications; sleep 3
swift Outils/fond-essai.swift "$RUNNER_TEMP/fond.png" || echo "Fond d'écran non changé"
defaults write local.task-manager accueilVu -bool true
sleep 1
TM_FENETRES_ATTENDUES=2 TM_CAPTURES="$CAPTURES" "$APP/Contents/MacOS/TaskManager" --verifier

echo "== Choix de l'écran"
long="$RUNNER_TEMP/Compte rendu de la réunion du 12 mars, version finale à relire.txt"
echo "trois" > "$long"; open -a TextEdit "$long"; sleep 2
clang -fobjc-arc -framework AppKit -undefined dynamic_lookup Outils/ecran-virtuel.m -o "$RUNNER_TEMP/ecran-virtuel"
"$RUNNER_TEMP/ecran-virtuel" & ecran=$!
sleep 6
defaults write local.task-manager accueilVu -bool true
TM_ECRAN="$ecran" TM_CAPTURES="$CAPTURES" "$APP/Contents/MacOS/TaskManager" --verifier-ecrans
kill "$ecran" 2>/dev/null || true
defaults delete local.task-manager cote; defaults delete local.task-manager reglette

open "$APP"; sleep 8
pid="$(pgrep -f "^$APP/Contents/MacOS/TaskManager")"
footprint "$pid" | head -n 5 || true
ps -o rss=,%cpu= -p "$pid"

echo "== Actions, au clavier sur l'app installée"
# Lancée d'ici, l'app reçoit les autorisations de la machine de test. Avec « open », elle n'en a aucune.
kill "$pid"
defaults write local.task-manager accueilVu -bool true
sleep 1
"$APP/Contents/MacOS/TaskManager" &
open -a TextEdit "$RUNNER_TEMP/Voyage.txt"; sleep 3
TM_CAPTURES="$CAPTURES" TM_ESSAIS="$RUNNER_TEMP" "$APP/Contents/MacOS/TaskManager" --verifier-actions
kill %1 || true

echo "== Icône dans le Finder"
for style in RegularLight RegularDark TintedDark; do
  defaults write -g AppleIconAppearanceTheme "$style"
  killall Finder Dock || true; sleep 3
  open -R "$APP"; sleep 3
  screencapture -x "$CAPTURES/27-icone-$style.png"
done
defaults delete -g AppleIconAppearanceTheme; killall Finder Dock || true; sleep 2

echo "== Désinstallation"
open "$APP"; sleep 3
mkdir -p "$DONNEES/Mises à jour"
echo "essai" >> "$JOURNAL"
"$APP/Contents/Resources/desinstaller.sh" --oui
open /Applications; sleep 2
screencapture -x "$CAPTURES/11-apres-desinstallation.png"
restes=0
for chemin in "$APP" "$DONNEES" "$JOURNAL" "$HOME/Library/Preferences/local.task-manager.plist"; do
  [ ! -e "$chemin" ] || { echo "Reste : $chemin"; restes=1; }
done
! pgrep -f "^$APP/" || restes=1
exit "$restes"
