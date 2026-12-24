#!/bin/bash
# Laedt die vorbereiteten Secrets per GitHub-CLI in das Repository.
#   hochladen.sh             pruefen, Liste zeigen, nach Rueckfrage hochladen
#   hochladen.sh --trocken   nur zeigen, was hochgeladen wuerde
#   hochladen.sh NAME ...    nur diese Secrets hochladen
# Repository: $TT_REPO (Standard dhartmann1979/n8schicht)
source "$(dirname "$0")/lib.sh"
braucht gh
trocken=0; auswahl=()
for a in "$@"; do case "$a" in --trocken) trocken=1 ;; *) auswahl+=("$a") ;; esac; done
gh auth status >/dev/null 2>&1 || stirb "Bitte zuerst bei GitHub anmelden: gh auth login"

titel "Vorpruefung"
if ! "$HERE/pruefen.sh"; then
  ja_nein "Die Pruefung meldet Fehler. Trotzdem hochladen?" n || stirb "Abgebrochen."
fi

[ ${#auswahl[@]} -gt 0 ] || auswahl=($ALLE_SECRETS)
liste=()
for s in "${auswahl[@]}"; do [ -s "$SECRETS/$s" ] && liste+=("$s"); done
[ ${#liste[@]} -gt 0 ] || stirb "Keine vorbereiteten Secrets in $SECRETS gefunden."

vorhanden=$(gh secret list --repo "$TT_REPO" --json name -q '.[].name' 2>/dev/null || true)
titel "Hochladen nach $TT_REPO"
for s in "${liste[@]}"; do
  if grep -qx "$s" <<<"$vorhanden"; then info "$s  ${C_WARN}(wird ueberschrieben)${C_0}"; else info "$s  (neu)"; fi
done
[ $trocken = 1 ] && { info "Trockenlauf – nichts hochgeladen."; exit 0; }
ja_nein "Diese ${#liste[@]} Secrets jetzt setzen?" j || stirb "Abgebrochen."
for s in "${liste[@]}"; do
  gh secret set "$s" --repo "$TT_REPO" < "$SECRETS/$s" && ok "$s gesetzt" || fehler "$s fehlgeschlagen"
done
info "Pruefen auf GitHub: Actions › 'Signierung pruefen' › Run workflow"
info "  oder:  gh workflow run ttalternativ-signierung.yml --repo $TT_REPO"
