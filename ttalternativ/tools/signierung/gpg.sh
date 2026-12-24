#!/bin/bash
# GPG-Release-Schluessel erzeugen (signiert SHA256SUMS, Linux-Pakete).
#   gpg.sh                 neuen Schluessel erzeugen (Ed25519, 3 Jahre gueltig)
#   gpg.sh import <datei>  vorhandenen privaten Schluessel (ASCII-armored) uebernehmen
# Ergebnis: Secrets GPG_PRIVATE_KEY und GPG_PASSPHRASE, oeffentlicher Schluessel + Widerrufszertifikat in quellen/.
source "$(dirname "$0")/lib.sh"
braucht gpg
ablage_anlegen
export GNUPGHOME="$TT_SIGN_DIR/gnupg"; mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"

exportieren() {
  local fpr=$1 pass=$2
  gpg --batch --pinentry-mode loopback --passphrase "$pass" --armor --export-secret-keys "$fpr" > "$QUELLEN/gpg-privat.asc"
  gpg --armor --export "$fpr" > "$QUELLEN/TTAlternativ-signing-key.asc"
  [ -f "$GNUPGHOME/openpgp-revocs.d/$fpr.rev" ] && cp "$GNUPGHOME/openpgp-revocs.d/$fpr.rev" "$QUELLEN/gpg-widerruf.rev"
  secret_setzen_datei GPG_PRIVATE_KEY "$QUELLEN/gpg-privat.asc"
  secret_setzen GPG_PASSPHRASE "$pass"
  # Probe: signieren und pruefen
  echo probe > "$GNUPGHOME/probe.txt"
  gpg --batch --yes --pinentry-mode loopback --passphrase "$pass" --local-user "$fpr" --armor --detach-sign "$GNUPGHOME/probe.txt"
  gpg --verify "$GNUPGHOME/probe.txt.asc" "$GNUPGHOME/probe.txt" 2>/dev/null && ok "Probesignatur erfolgreich"
  rm -f "$GNUPGHOME/probe.txt"*
  info "Fingerabdruck: $fpr"
  info "Oeffentlicher Schluessel: $QUELLEN/TTAlternativ-signing-key.asc"
  info "Widerrufszertifikat (gut aufheben): $QUELLEN/gpg-widerruf.rev"
}

titel "GPG-Release-Schluessel"
if [ "${1:-}" = import ]; then
  f=$(datei_pfad "${2:?Datei angeben}")
  pass=$(frage_geheim "Passphrase des Schluessels")
  gpg --batch --pinentry-mode loopback --passphrase "$pass" --import "$f"
  fpr=$(gpg --batch --with-colons --list-secret-keys | awk -F: '/^fpr/ {print $10; exit}')
  exportieren "$fpr" "$pass"; exit 0
fi

vorhanden=$(gpg --batch --with-colons --list-secret-keys 2>/dev/null | awk -F: '/^fpr/ {print $10; exit}')
if [ -n "$vorhanden" ] && ! ja_nein "Es gibt schon einen Release-Schluessel ($vorhanden). Trotzdem einen neuen erzeugen?" n; then
  hat_secret GPG_PASSPHRASE || stirb "Passphrase fehlt in $SECRETS/GPG_PASSPHRASE"
  exportieren "$vorhanden" "$(secret GPG_PASSPHRASE)"; exit 0
fi

name=$(frage "Name im Schluessel" "TTAlternativ Release")
mail=$(frage "E-Mail im Schluessel (wird oeffentlich sichtbar)" "")
[ -n "$mail" ] || stirb "Bitte eine E-Mail-Adresse angeben (z. B. eine GitHub-noreply-Adresse)."
dauer=$(frage "Gueltigkeit" "3y")
pass=$(neues_passwort 40)
gpg --batch --pinentry-mode loopback --passphrase "$pass" --quick-generate-key "$name <$mail>" ed25519 sign "$dauer"
fpr=$(gpg --batch --with-colons --list-secret-keys "$mail" | awk -F: '/^fpr/ {f=$10} END {print f}')
ok "Schluessel erzeugt"
exportieren "$fpr" "$pass"
