#!/bin/bash
# Prépare le certificat qui signe toutes les versions publiées. À lancer une seule fois, sur le Mac de qui publie l'app.
# Il reprend le certificat « Task Manager (local) » du trousseau s'il existe : macOS garde alors les autorisations déjà
# données à l'app. Sinon, il en crée un. Il est rangé sur ce Mac, puis copié pour le secret GitHub « CERTIFICAT ».
# Le garder : avec un autre certificat, les apps déjà installées refuseraient les mises à jour.
# Usage : creer-certificat.sh [--nouveau]   ne reprend pas celui du trousseau
#         creer-certificat.sh <dossier>     en crée un dans ce dossier, sans rien copier : pour les essais
set -euo pipefail
NOM="Task Manager (local)"
openssl=${OPENSSL:-/usr/bin/openssl}
nouveau=non essai=non
dossier="$HOME/Library/Application Support/Task-Manager-signature"
case "${1:-}" in
  "") ;;
  --nouveau) nouveau=oui ;;
  *) dossier=$1 nouveau=oui essai=oui ;;
esac

creer() {
  cat > "$temporaire/certificat.cnf" <<FIN
[req]
distinguished_name = nom
x509_extensions = usage
prompt = no
[nom]
CN = $NOM
[usage]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
FIN
  "$openssl" req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$temporaire/certificat.cnf" \
    -keyout "$temporaire/cle.pem" -out "$temporaire/certificat.pem" 2>/dev/null
}

# Le trousseau n'exporte que tout à la fois : ne garder que le certificat voulu et sa clé.
reprendre() {
  local empreinte=$1 f publique=""
  echo "Certificat trouvé dans le trousseau. macOS va demander ton mot de passe pour le lire : choisis « Autoriser »."
  security export -k "$HOME/Library/Keychains/login.keychain-db" -t identities -f pkcs12 \
    -P "$(cat "$temporaire/mot-de-passe")" -o "$temporaire/tout.p12" >/dev/null
  "$openssl" pkcs12 -in "$temporaire/tout.p12" -passin "file:$temporaire/mot-de-passe" -nodes 2>/dev/null \
    | awk -v base="$temporaire/morceau" '/^-----BEGIN/ { n++; ecrire = 1 } ecrire { print > (base "-" n ".pem") } /^-----END/ { ecrire = 0 }'
  for f in "$temporaire"/morceau-*.pem; do
    if grep -q 'BEGIN CERTIFICATE' "$f" \
      && [ "$("$openssl" x509 -in "$f" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')" = "$empreinte" ]; then
      cp "$f" "$temporaire/certificat.pem"
      publique=$("$openssl" x509 -in "$f" -noout -pubkey)
    fi
  done
  [ -n "$publique" ] || return 1
  for f in "$temporaire"/morceau-*.pem; do
    if grep -q 'PRIVATE KEY' "$f" && [ "$("$openssl" pkey -in "$f" -pubout 2>/dev/null)" = "$publique" ]; then
      cp "$f" "$temporaire/cle.pem"
      return 0
    fi
  done
  return 1
}

if [ ! -s "$dossier/secret" ]; then
  umask 077
  mkdir -p "$dossier"
  temporaire=$(mktemp -d)
  trap 'rm -rf "${temporaire:?}"' EXIT
  "$openssl" rand -hex 24 > "$temporaire/mot-de-passe"
  existant=""
  if [ "$nouveau" = non ]; then
    existant=$(security find-certificate -c "$NOM" -Z "$HOME/Library/Keychains/login.keychain-db" 2>/dev/null | awk '/SHA-1 hash:/ { print $3; exit }' || true)
  fi
  if [ -z "$existant" ]; then
    creer
  elif ! reprendre "$existant"; then
    echo "Le certificat du trousseau n'a pas pu être lu. Rien n'a été créé." >&2
    echo "Relance ce script, ou ajoute --nouveau : les autorisations macOS de l'app seront alors à redonner une fois." >&2
    exit 1
  fi
  "$openssl" pkcs12 -export -inkey "$temporaire/cle.pem" -in "$temporaire/certificat.pem" \
    -out "$temporaire/certificat.p12" -passout "file:$temporaire/mot-de-passe"
  # Un seul secret à coller : le mot de passe, puis le certificat.
  echo "$(cat "$temporaire/mot-de-passe"):$("$openssl" base64 -A -in "$temporaire/certificat.p12")" > "$dossier/secret"
fi
if [ "$essai" = oui ]; then exit 0; fi

# Marqué confidentiel : les gestionnaires de presse-papiers ne l'enregistrent pas.
osascript -l JavaScript - "$dossier/secret" >/dev/null <<'FIN'
function run(arguments) {
  ObjC.import("AppKit")
  const secret = $.NSString.stringWithContentsOfFileEncodingError(arguments[0], $.NSUTF8StringEncoding, null)
    .stringByTrimmingCharactersInSet($.NSCharacterSet.whitespaceAndNewlineCharacterSet)
  const board = $.NSPasteboard.generalPasteboard
  board.clearContents
  board.setStringForType(secret, "public.utf8-plain-text")
  board.setStringForType("", "org.nspasteboard.ConcealedType")
}
FIN
echo "Certificat copié. Colle-le dans le secret GitHub « CERTIFICAT »."
echo "Il est gardé dans : $dossier"
