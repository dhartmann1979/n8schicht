#!/bin/sh
# TTAlternativ – installieren, aktualisieren, Rechte reparieren, entfernen
#
#   ./ttalternativ-install.sh              neueste Version (.deb/.rpm, sonst portabel nach ~/.local)
#   ./ttalternativ-install.sh --portable   immer nach ~/.local, ohne sudo
#   ./ttalternativ-install.sh --rechte     nur Berechtigungen prüfen und korrigieren
#   ./ttalternativ-install.sh --entfernen
set -eu
REPO=dhartmann1979/n8schicht; TAG=ttalternativ-v; ID=de.tafkardarso.ttalternativ
DATEN="${XDG_DATA_HOME:-$HOME/.local/share}"; ZIEL="$DATEN/ttalternativ-app"; BIN="$HOME/.local/bin"
sag() { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
halt() { printf '\033[1;31mFehler:\033[0m %s\n' "$*" >&2; exit 1; }
hat() { command -v "$1" >/dev/null 2>&1; }
als_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }

rechte() {
  for d in "$ZIEL" "$DATEN/$ID"; do
    [ -e "$d" ] || continue
    if [ -n "$(find "$d" ! -user "$(id -u)" -print 2>/dev/null | head -1)" ]; then
      sag "Falscher Besitzer in $d, wird korrigiert"; als_root chown -R --no-dereference "$(id -u):$(id -g)" "$d"
    fi
    chmod -R u+rwX "$d"
  done
  [ ! -e "$ZIEL/ttalternativ" ] || chmod 755 "$ZIEL/ttalternativ"
  if [ -d /opt/ttalternativ ] && [ -n "$(find /opt/ttalternativ \( ! -user 0 -o -perm -0002 ! -type l \) -print 2>/dev/null | head -1)" ]; then
    sag "Rechte in /opt/ttalternativ werden korrigiert"
    als_root chown -R --no-dereference 0:0 /opt/ttalternativ; als_root chmod -R u+rwX,go+rX,go-w /opt/ttalternativ
  fi
  sag "Berechtigungen in Ordnung"
}

entfernen() {
  if hat dpkg && dpkg -s ttalternativ >/dev/null 2>&1; then als_root apt-get remove -y ttalternativ
  elif hat rpm && rpm -q ttalternativ >/dev/null 2>&1; then
    if hat dnf; then als_root dnf remove -y ttalternativ; else als_root zypper -n rm ttalternativ; fi
  fi
  rm -rf "$ZIEL"; rm -f "$BIN/ttalternativ" "$DATEN/applications/$ID.desktop" "$DATEN/icons/hicolor/256x256/apps/$ID.png" "$DATEN/icons/hicolor/scalable/apps/$ID.svg"
  sag "Entfernt. Eigene Alben und Einstellungen liegen noch in $DATEN/$ID."
}

PORTABEL=0
case "${1:-}" in
  --rechte) rechte; exit ;;
  --entfernen) entfernen; exit ;;
  --portable) PORTABEL=1 ;;
  "") ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || halt "Dieses Skript ist für Linux auf x86_64."
[ "$(id -u)" != 0 ] || [ $PORTABEL = 0 ] || halt "Portabel bitte ohne root installieren."
hat curl || halt "curl fehlt."
sag "Suche die neueste Version"
V=$(curl -fsSL "https://api.github.com/repos/$REPO/releases?per_page=100" | sed -n "s/.*\"tag_name\": *\"$TAG\([0-9][0-9.]*\)\".*/\1/p" | sort -V | tail -1)
[ -n "$V" ] || halt "Keine veröffentlichte Version gefunden."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; B="https://github.com/$REPO/releases/download/$TAG$V"
hole() {
  curl -fL --progress-bar -o "$T/$1" "$B/$1"; curl -fsSL -o "$T/SHA256SUMS" "$B/SHA256SUMS"
  (cd "$T" && grep "  $1\$" SHA256SUMS | sha256sum -c - >/dev/null) || halt "Die Prüfsumme stimmt nicht."
  sag "Prüfsumme in Ordnung"
}
if [ $PORTABEL = 0 ] && hat apt-get; then
  F="ttalternativ_${V}_amd64.deb"; hole "$F"; chmod 755 "$T"; als_root apt-get install -y "$T/$F"
elif [ $PORTABEL = 0 ] && { hat dnf || hat zypper; }; then
  F="ttalternativ-$V-1.x86_64.rpm"; hole "$F"
  if hat dnf; then als_root dnf install -y "$T/$F"; else als_root zypper -n in --allow-unsigned-rpm "$T/$F"; fi
else
  F="TTAlternativ-$V-linux-x86_64.tar.gz"; hole "$F"
  rm -rf "$ZIEL.neu"; mkdir -p "$ZIEL.neu" "$BIN" "$DATEN/applications" "$DATEN/icons/hicolor/256x256/apps" "$DATEN/icons/hicolor/scalable/apps"
  tar -xzf "$T/$F" -C "$ZIEL.neu" --strip-components=1; rm -rf "$ZIEL"; mv "$ZIEL.neu" "$ZIEL"
  ln -sf "$ZIEL/ttalternativ" "$BIN/ttalternativ"
  I="$ZIEL/data/flutter_assets/assets/icon/hicolor"
  cp "$I/256.png" "$DATEN/icons/hicolor/256x256/apps/$ID.png"; cp "$I/scalable.svg" "$DATEN/icons/hicolor/scalable/apps/$ID.svg"
  printf '[Desktop Entry]\nType=Application\nName=TTAlternativ\nComment=Inhalte und Stift bequem verwalten\nExec="%s"\nIcon=%s\nStartupWMClass=%s\nCategories=AudioVideo;Audio;Education;\n' "$ZIEL/ttalternativ" "$ID" "$ID" > "$DATEN/applications/$ID.desktop"
fi
rechte
sag "Fertig: TTAlternativ $V steht im Anwendungsmenü."
