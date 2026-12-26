#!/bin/bash
# Lancé par l'app pour se mettre à jour. Les données et les réglages ne sont pas touchés.
# Usage : remplacer.sh <processus à attendre> <app en place> <nouvelle app> <dossier de travail> <numéro> <exigence de signature>
# À tout moment, une app complète est en place : la nouvelle est copiée et contrôlée à côté, puis les deux sont échangées.
set -uo pipefail
pid=$1 app=$2 nouvelle=$3 dossier=$4 numero=$5 exigence=$6
# Sur le même disque que l'app, pour que l'échange soit un simple changement de nom. L'app l'efface si le script est coupé.
chantier="$(dirname "$app")/.Task Manager en cours"
prete="$chantier/Task Manager.app"
journal="$HOME/Library/Logs/Task Manager.log"
# La fermeture de session n'arrête pas le script au milieu.
trap '' HUP INT TERM
noter() { echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) mise à jour : $1" >> "$journal"; }
tourne() { ps -axww -o command= | programme="$app/Contents/MacOS/TaskManager" awk 'index($0, ENVIRON["programme"]) == 1 { vu = 1 } END { exit !vu }'; }
# « -g » : sans passer devant l'app utilisée à ce moment.
ouvrir() { open -g "$app"; }
# Ne plus proposer cette version : sinon l'app se fermerait toutes les six heures pour rien.
refuser() { echo "$numero" > "$dossier/refusee"; noter "$1"; }

preparer() {
  rm -rf "${chantier:?}"
  mkdir -m 700 "$chantier" && ditto "$nouvelle" "$prete" || return 1
  # Contrôle de la copie qui sera ouverte, et non du fichier de départ, qui a pu changer.
  codesign --verify --strict -R="$exigence" "$prete" && [ "$(plutil -extract CFBundleVersion raw "$prete/Contents/Info.plist")" = "$numero" ]
}

# renamex_np avec RENAME_SWAP (2) : macOS échange les deux apps d'un coup, sans instant où il en manque une.
js='function run(a) { ObjC.bindFunction("renamex_np", ["int", ["char *", "char *", "unsigned int"]]); return $.renamex_np(a[0], a[1], 2) }'
echange_direct() { [ "$(osascript -l JavaScript -e "$js" "$prete" "$app" 2>/dev/null)" = 0 ]; }

# Met à la place de l'app celle du chantier, et inversement.
echanger() {
  echange_direct && return
  # Disque qui ne sait pas échanger : deux changements de nom qui se suivent.
  noter "échange en deux temps"
  mv "$app" "$chantier/ancienne.app" || return 1
  if ! mv "$prete" "$app"; then mv "$chantier/ancienne.app" "$app"; return 1; fi
  mv "$chantier/ancienne.app" "$prete"
}

demarre() {
  ouvrir || return 1
  for _ in $(seq 20); do tourne && break; sleep 0.5; done
  # Toujours là quelques secondes après : pas de plantage au démarrage.
  sleep 5
  tourne
}

for _ in $(seq 60); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
if kill -0 "$pid" 2>/dev/null; then noter "l'app ne s'est pas fermée, rien n'a changé"; exit 1; fi

if ! preparer; then
  refuser "la version $numero n'a pas pu être copiée ou n'a pas la bonne signature, rien n'a changé"
  rm -rf "${chantier:?}"
  ouvrir
  exit 1
fi
if ! echanger; then
  refuser "macOS a refusé de déplacer l'app, rien n'a changé"
  rm -rf "${chantier:?}"
  ouvrir
  exit 1
fi
if demarre; then
  rm -rf "$nouvelle" "${chantier:?}"
  noter "version $numero installée"
elif echanger; then
  refuser "la version $numero n'a pas démarré, la précédente est remise en place"
  rm -rf "${chantier:?}"
  ouvrir
  exit 1
else
  # La précédente reste dans le chantier.
  refuser "la version $numero n'a pas démarré, et la précédente n'a pas pu être remise en place"
  exit 1
fi
