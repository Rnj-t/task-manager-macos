#!/bin/bash
# Retire Task Manager et tout ce qu'il a créé. L'app elle-même va à la corbeille.
#   --oui          ne demande pas de confirmation
set -uo pipefail

NOM="Task Manager"
IDENTIFIANT="local.task-manager"
APP="${TM_APP:-/Applications/$NOM.app}"
CONFIRME=non; EFFACER_SCRIPT=non; PROBLEMES=0

while [ $# -gt 0 ]; do
  case "$1" in
    --oui) CONFIRME=oui ;;
    --app) shift; APP="${1:?chemin manquant}" ;;
    --effacer-script) EFFACER_SCRIPT=oui ;;
    *) echo "Option inconnue : $1" >&2; exit 2 ;;
  esac
  shift
done

dire() { printf '• %s\n' "$*"; }
probleme() { printf '! %s\n' "$*" >&2; PROBLEMES=1; }

if [ "$CONFIRME" = non ]; then
  read -r -p "Désinstaller Task Manager, ses réglages et ses autorisations ? [o/N] " reponse
  case "$reponse" in o|O|oui|Oui) ;; *) echo "Rien n'a changé."; exit 0 ;; esac
fi

# On ne touche qu'à notre app, même si le chemin donné est faux.
if [ -d "$APP" ]; then
  trouve="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist" 2>/dev/null)"
  if [ "$trouve" != "$IDENTIFIANT" ]; then
    echo "Erreur : $APP n'est pas Task Manager. Rien n'a changé." >&2
    exit 1
  fi
  # À faire tant que l'app existe : elle seule peut se retirer du démarrage.
  "$APP/Contents/MacOS/TaskManager" --retirer-ouverture >/dev/null 2>&1 \
    && dire "Ouverture au démarrage retirée" || probleme "L'ouverture au démarrage n'a pas pu être retirée."
fi

pkill -f "^$APP/Contents/MacOS/TaskManager" 2>/dev/null
for _ in $(seq 50); do pgrep -f "^$APP/Contents/MacOS/TaskManager" >/dev/null || break; sleep 0.1; done

# AccessibilityPerTarget existe depuis macOS 27.3 (accès app par app).
for service in Accessibility AccessibilityPerTarget ScreenCapture; do
  tccutil reset "$service" "$IDENTIFIANT" >/dev/null 2>&1 || dire "Autorisation $service : rien à retirer"
done
dire "Autorisations remises à zéro"

defaults delete "$IDENTIFIANT" >/dev/null 2>&1
rm -rf "$HOME/Library/Preferences/$IDENTIFIANT.plist" \
       "$HOME/Library/Caches/$IDENTIFIANT" \
       "$HOME/Library/HTTPStorages/$IDENTIFIANT" \
       "$HOME/Library/Saved Application State/$IDENTIFIANT.savedState" \
       "$HOME/Library/Logs/$NOM.log" \
       "$HOME/Library/Application Support/$NOM" \
       "$(dirname "$APP")/.$NOM en cours" || probleme "Certains fichiers n'ont pas pu être supprimés."
dire "Réglages et fichiers supprimés"

if [ -d "$APP" ]; then
  if /usr/bin/trash "$APP" 2>/dev/null || mv "$APP" "$HOME/.Trash/$NOM $(date +%Y-%m-%d-%H%M%S).app" 2>/dev/null; then
    dire "App mise à la corbeille"
  else
    probleme "L'app n'a pas pu être déplacée. Mets-la à la corbeille depuis le dossier Applications."
    open -R "$APP"
  fi
fi

[ "$EFFACER_SCRIPT" = oui ] && rm -f -- "$0"
[ "$PROBLEMES" = 0 ] && dire "Task Manager est désinstallé."
exit "$PROBLEMES"
