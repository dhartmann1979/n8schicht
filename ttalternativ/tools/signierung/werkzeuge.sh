#!/bin/bash
# Prueft und installiert alle Werkzeuge, die die Signier-Einrichtung braucht.
#   werkzeuge.sh            pruefen und fehlende auf Nachfrage installieren
#   werkzeuge.sh --pruefen  nur pruefen, nichts installieren
source "$(dirname "$0")/lib.sh"

RCODESIGN_VERSION="${RCODESIGN_VERSION:-0.29.0}"   # gleiche Version wie in release.yml
BIN="$HOME/.local/bin"

paketmanager() {
  for pm in apt-get dnf pacman zypper; do command -v $pm >/dev/null 2>&1 && { echo $pm; return; }; done
  echo unbekannt
}
PM=$(paketmanager)

# Paketname je Werkzeug und Paketmanager
paket() {
  case "$PM:$1" in
    *:openssl) echo openssl ;;
    *:gpg) case $PM in pacman) echo gnupg ;; *) echo gnupg2 ;; esac ;;
    apt-get:keytool) echo openjdk-21-jre-headless ;;
    dnf:keytool) echo java-21-openjdk-headless ;;
    pacman:keytool) echo jre-openjdk-headless ;;
    zypper:keytool) echo java-21-openjdk-headless ;;
    *:gh) case $PM in pacman) echo github-cli ;; *) echo gh ;; esac ;;
    *:rclone) echo rclone ;;
    *:curl) echo curl ;;
    *:tar) echo tar ;;
    *:python3) case $PM in pacman) echo python ;; *) echo python3 ;; esac ;;
  esac
}

installiere_pakete() {
  [ $# -gt 0 ] || return 0
  info "Installiere mit $PM: $*"
  case $PM in
    apt-get) sudo apt-get update -qq && sudo apt-get install -y "$@" ;;
    dnf) sudo dnf install -y "$@" ;;
    pacman) sudo pacman -S --needed --noconfirm "$@" ;;
    zypper) sudo zypper --non-interactive install "$@" ;;
    *) warn "Unbekannter Paketmanager – bitte von Hand installieren: $*"; return 1 ;;
  esac
}

installiere_rcodesign() {
  mkdir -p "$BIN"; local t; t=$(mktemp -d)
  curl -fsSL "https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign%2F${RCODESIGN_VERSION}/apple-codesign-${RCODESIGN_VERSION}-x86_64-unknown-linux-musl.tar.gz" | tar xz -C "$t"
  install -m 755 "$t"/apple-codesign-*/rcodesign "$BIN/rcodesign"; rm -rf "$t"
  ok "rcodesign $RCODESIGN_VERSION nach $BIN installiert"
}

titel "Werkzeuge fuer die Signierung (Paketmanager: $PM)"
PFLICHT="openssl gpg keytool gh curl tar python3"
OPTIONAL="rclone"
fehlend=()
for t in $PFLICHT; do
  if command -v "$t" >/dev/null 2>&1; then ok "$t"; else fehler "$t fehlt (Pflicht)"; fehlend+=("$(paket "$t")"); fi
done
for t in $OPTIONAL; do
  if command -v "$t" >/dev/null 2>&1; then ok "$t"; else
    case $t in
      rclone) warn "rclone fehlt – nur noetig fuer die Sicherung nach Google Drive/OneDrive" ;;
    esac
    fehlend+=("$(paket "$t")")
  fi
done
command -v rcodesign >/dev/null 2>&1 && ok "rcodesign ($(rcodesign --version 2>/dev/null | head -1))" || warn "rcodesign fehlt – nur noetig fuer Apple (macOS/iOS)"

as=$(ls -d "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)
[ -n "$as" ] && [ -x "$as/apksigner" ] && ok "apksigner ($as)" || info "${C_DIM}apksigner nicht gefunden – nur fuer lokale Android-Probesignatur, der Keystore wird mit keytool erzeugt${C_0}"

if ! command -v gh >/dev/null 2>&1 || ! gh auth status >/dev/null 2>&1; then
  warn "GitHub-CLI nicht angemeldet – vor dem Hochladen: gh auth login"
else ok "gh ist bei GitHub angemeldet"; fi

[ "${1:-}" = --pruefen ] && exit 0
case ":$PATH:" in *":$BIN:"*) ;; *) warn "$BIN steht nicht im PATH – bitte in ~/.bashrc ergaenzen: export PATH=\"\$HOME/.local/bin:\$PATH\"" ;; esac

if [ ${#fehlend[@]} -gt 0 ] && ja_nein "Fehlende Pakete installieren (${fehlend[*]})?" j; then
  installiere_pakete "${fehlend[@]}" || true
fi
if ! command -v rcodesign >/dev/null 2>&1 && ja_nein "rcodesign $RCODESIGN_VERSION fuer Apple installieren (nach ~/.local/bin)?" j; then installiere_rcodesign; fi
ok "Fertig."
