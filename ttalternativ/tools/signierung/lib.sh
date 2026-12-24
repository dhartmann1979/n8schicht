#!/bin/bash
# Gemeinsame Funktionen der Signier-Einrichtung (wird von den anderen Skripten per "source" geladen).
#
# Ablage aller Schluessel, Zertifikate und Passwoerter:
#   $TT_SIGN_DIR  (Standard: ~/TTAlternativ-Signierung)
#     secrets/<NAME>   eine Datei je GitHub-Secret, Inhalt = exakter Secret-Wert
#     quellen/         Originaldateien (Schluessel, CSR, Zertifikate, Keystore, Profile)
#     gnupg/           eigener GPG-Schluesselbund nur fuer Releases
# Das Verzeichnis liegt bewusst AUSSERHALB des Git-Repos und ist nur fuer Sie lesbar (chmod 700).

set -euo pipefail
umask 077

TT_SIGN_DIR="${TT_SIGN_DIR:-$HOME/TTAlternativ-Signierung}"
TT_REPO="${TT_REPO:-dhartmann1979/n8schicht}"
SECRETS="$TT_SIGN_DIR/secrets"
QUELLEN="$TT_SIGN_DIR/quellen"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Bundle-IDs der App (muessen zu Apple-App-ID und Provisioning-Profil passen)
TT_APPLE_BUNDLE_ID="de.tafkardarso.ttalternativ"
TT_ANDROID_APP_ID="de.tafkardarso.ttalternativ"

# Alle Secrets, die .github/workflows/ttalternativ-release.yml kennt, gruppiert nach Plattform.
GRUPPE_GPG="GPG_PRIVATE_KEY GPG_PASSPHRASE"
GRUPPE_ANDROID="ANDROID_KEYSTORE_BASE64 ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_ALIAS ANDROID_KEY_PASSWORD"
GRUPPE_MACOS="APPLE_CERT_P12_BASE64 APPLE_CERT_PASSWORD APPLE_API_ISSUER APPLE_API_KEY_ID APPLE_API_PRIVATE_KEY"
ALLE_SECRETS="$GRUPPE_GPG $GRUPPE_ANDROID $GRUPPE_MACOS"

if [ -t 1 ]; then
  C_OK=$'\e[32m'; C_WARN=$'\e[33m'; C_ERR=$'\e[31m'; C_H=$'\e[1;36m'; C_DIM=$'\e[2m'; C_0=$'\e[0m'
else
  C_OK=; C_WARN=; C_ERR=; C_H=; C_DIM=; C_0=
fi
titel()  { printf '\n%s== %s ==%s\n' "$C_H" "$*" "$C_0"; }
ok()     { printf '%s  ✔ %s%s\n' "$C_OK" "$*" "$C_0"; }
warn()   { printf '%s  ! %s%s\n' "$C_WARN" "$*" "$C_0" >&2; }
fehler() { printf '%s  ✘ %s%s\n' "$C_ERR" "$*" "$C_0" >&2; }
info()   { printf '    %s\n' "$*"; }
stirb()  { fehler "$*"; exit 1; }

# Eingaben von der Konsole; ohne Terminal (z. B. Tests) von stdin
TTY=/dev/tty; { : </dev/tty; } 2>/dev/null || TTY=/dev/stdin

# frage "Text" [Vorgabe]  -> Antwort auf stdout
frage() {
  local antwort
  if [ -n "${2:-}" ]; then read -r -p "  ? $1 [$2]: " antwort <"$TTY"; echo "${antwort:-$2}"
  else read -r -p "  ? $1: " antwort <"$TTY"; echo "$antwort"; fi
}
# frage_geheim "Text" -> Eingabe ohne Echo
frage_geheim() { local a; read -r -s -p "  ? $1: " a <"$TTY"; echo >&2; echo "$a"; }
# ja_nein "Text" [j|n]
ja_nein() {
  local v="${2:-n}" a; a=$(frage "$1 (j/n)" "$v")
  case "$a" in j|J|ja|Ja|y|Y|yes) return 0 ;; *) return 1 ;; esac
}

# Starkes Zufallspasswort (nur Buchstaben/Ziffern, damit es in jedem Werkzeug funktioniert)
neues_passwort() { local p; p=$(openssl rand -base64 96 | LC_ALL=C tr -dc 'A-Za-z0-9'); printf '%s' "${p:0:${1:-32}}"; }

ablage_anlegen() {
  mkdir -p "$SECRETS" "$QUELLEN"
  chmod 700 "$TT_SIGN_DIR" "$SECRETS" "$QUELLEN"
  if [ ! -f "$TT_SIGN_DIR/LIESMICH.txt" ]; then
    cat > "$TT_SIGN_DIR/LIESMICH.txt" <<TXT
TTAlternativ – Signierschluessel
===================================
Dieses Verzeichnis enthaelt private Schluessel und Passwoerter.
NIEMALS in ein Git-Repository kopieren, nicht unverschluesselt in die Cloud legen.
Sicherung: tools/signierung/sicherung.sh sichern   (verschluesselt, optional nach Google Drive/OneDrive)
secrets/<NAME>  = Wert des gleichnamigen GitHub-Secrets
quellen/        = Originaldateien
TXT
  fi
}

# secret_setzen NAME WERT   bzw.  secret_setzen_datei NAME DATEI
secret_setzen() {
  ablage_anlegen
  if [ -s "$SECRETS/$1" ] && [ "$(cat "$SECRETS/$1")" != "$2" ]; then
    cp -p "$SECRETS/$1" "$SECRETS/$1.alt-$(date +%Y%m%d-%H%M%S)"
  fi
  printf '%s' "$2" > "$SECRETS/$1"; chmod 600 "$SECRETS/$1"
  ok "Secret vorbereitet: $1"
}
secret_setzen_datei() { secret_setzen "$1" "$(cat "$2")"; }
secret_base64_aus_datei() { secret_setzen "$1" "$(base64 -w0 "$2")"; }

# secret NAME -> Wert. Im Pruefmodus fuer GitHub Actions (TT_AUS_UMGEBUNG=1) aus der Umgebung.
secret() {
  if [ "${TT_AUS_UMGEBUNG:-0}" = 1 ]; then printf '%s' "${!1:-}"
  elif [ -f "$SECRETS/$1" ]; then cat "$SECRETS/$1"
  fi
}
hat_secret() { [ -n "$(secret "$1")" ]; }

braucht() {
  local fehlt=()
  for t in "$@"; do command -v "$t" >/dev/null 2>&1 || fehlt+=("$t"); done
  [ ${#fehlt[@]} -eq 0 ] || stirb "Fehlende Werkzeuge: ${fehlt[*]} – bitte zuerst tools/signierung/werkzeuge.sh ausfuehren."
}

# Pfad einer vom Benutzer genannten Datei pruefen (~ aufloesen)
datei_pfad() {
  local p="${1/#\~/$HOME}"
  [ -f "$p" ] || stirb "Datei nicht gefunden: $p"
  realpath "$p"
}
