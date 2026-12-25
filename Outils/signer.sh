#!/bin/bash
# Signe une app avec le certificat SIGNATURE (empreinte SHA-1), puis contrôle le résultat.
# Usage : signer.sh <app>
# L'exigence est écrite en clair : macOS rattache les autorisations à cet identifiant, à ce certificat et à cette version au moins.
# Ne jamais baisser la version : les autorisations seraient à redonner, et les mises à jour refusées.
set -euo pipefail
app=$1
exigence="identifier \"local.task-manager\" and certificate leaf = H\"$SIGNATURE\" and info[CFBundleShortVersionString] >= \"0.9.1\""
codesign --force --options runtime --sign "$SIGNATURE" --identifier local.task-manager -r="designated => $exigence" "$app"
codesign --verify --strict -R="$exigence" "$app"
