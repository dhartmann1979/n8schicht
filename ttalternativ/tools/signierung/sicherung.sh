#!/bin/bash
# Verschluesselte Sicherung der Signier-Ablage – lokal und optional in Google Drive / OneDrive (per rclone).
#   sicherung.sh cloud-einrichten [gdrive|onedrive]   Cloud-Verbindung anlegen (Anmeldung im Browser)
#   sicherung.sh sichern                              Archiv verschluesseln, lokal ablegen, in alle Cloud-Ziele kopieren
#   sicherung.sh liste                                vorhandene Sicherungen (lokal und Cloud) anzeigen
#   sicherung.sh wiederherstellen [datei|ziel]        neueste (oder genannte) Sicherung entschluesseln und auspacken
#
# Verschluesselt wird VOR dem Hochladen mit GPG (AES-256) und einem Sicherungs-Passwort, das NUR Sie kennen.
# Weder Google noch Microsoft sehen die Schluessel. Ohne dieses Passwort ist die Sicherung wertlos – notieren!
# Konfiguration: $TT_SIGN_DIR/../TTAlternativ-Signierung-Sicherungen/ziele.conf (eine rclone-Zeile je Ziel)
source "$(dirname "$0")/lib.sh"
braucht gpg tar
LOKAL="${TT_SICHERUNG_DIR:-$(dirname "$TT_SIGN_DIR")/TTAlternativ-Signierung-Sicherungen}"
ZIELE="$LOKAL/ziele.conf"
ORDNER="Sicherungen/TTAlternativ-Signierung"
mkdir -p "$LOKAL"; chmod 700 "$LOKAL"; touch "$ZIELE"
ziele() { grep -v '^\s*#' "$ZIELE" | grep -v '^\s*$' || true; }
gpg_tmp() { export GNUPGHOME; GNUPGHOME=$(mktemp -d); }

case "${1:-}" in
  cloud-einrichten)
    braucht rclone
    art=${2:-$(frage "Welcher Dienst? gdrive oder onedrive" "gdrive")}
    case "$art" in
      gdrive)   name=tt-gdrive;   typ=drive;    extra=(scope=drive.file) ;;   # Zugriff nur auf eigene, von rclone angelegte Dateien
      onedrive) name=tt-onedrive; typ=onedrive; extra=() ;;
      *) stirb "Unbekannt: $art (gdrive oder onedrive)" ;;
    esac
    if rclone listremotes | grep -qx "$name:"; then ok "rclone-Verbindung $name existiert bereits"
    else
      info "Gleich oeffnet sich der Browser zur Anmeldung bei $( [ $typ = drive ] && echo Google || echo Microsoft )."
      rclone config create "$name" "$typ" "${extra[@]}" \
        || stirb "Automatische Einrichtung fehlgeschlagen – bitte 'rclone config' von Hand ausfuehren (Name: $name)."
    fi
    rclone mkdir "$name:$ORDNER" && rclone lsd "$name:Sicherungen" >/dev/null && ok "Zugriff auf $name:$ORDNER funktioniert"
    grep -qx "$name:$ORDNER" "$ZIELE" || echo "$name:$ORDNER" >> "$ZIELE"
    ok "Ziel eingetragen: $name:$ORDNER" ;;

  sichern)
    [ -d "$TT_SIGN_DIR" ] || stirb "Keine Ablage unter $TT_SIGN_DIR"
    pw1=$(frage_geheim "Sicherungs-Passwort (mind. 12 Zeichen, NICHT vergessen)")
    [ ${#pw1} -ge 12 ] || stirb "Zu kurz."
    pw2=$(frage_geheim "Sicherungs-Passwort wiederholen")
    [ "$pw1" = "$pw2" ] || stirb "Passwoerter stimmen nicht ueberein."
    datei="$LOKAL/TTAlternativ-Signierung-$(date +%Y%m%d-%H%M%S).tar.gz.gpg"
    gpg_tmp
    tar -C "$(dirname "$TT_SIGN_DIR")" --exclude='S.gpg-agent*' --exclude='S.keyboxd' --exclude='*.lock' -czf - "$(basename "$TT_SIGN_DIR")" \
      | gpg --batch --pinentry-mode loopback --passphrase-fd 3 --symmetric --cipher-algo AES256 --s2k-digest-algo SHA512 \
            --s2k-count 65011712 -o "$datei" 3<<<"$pw1"
    # Gegenprobe: laesst sich die Sicherung mit dem Passwort wieder oeffnen?
    n=$(gpg --batch --pinentry-mode loopback --passphrase-fd 3 -d "$datei" 3<<<"$pw1" 2>/dev/null | tar -tzf - | wc -l)
    rm -rf "$GNUPGHOME"
    [ "$n" -gt 0 ] || stirb "Gegenprobe fehlgeschlagen – Sicherung unbrauchbar."
    ok "Sicherung erstellt und geprueft ($n Eintraege): $datei"
    if [ -z "$(ziele)" ]; then
      warn "Kein Cloud-Ziel eingerichtet. Mit 'sicherung.sh cloud-einrichten gdrive' bzw. 'onedrive' nachholen."
    else
      braucht rclone
      while read -r z; do
        if rclone copy "$datei" "$z" && rclone lsf "$z" | grep -qx "$(basename "$datei")"; then ok "Hochgeladen nach $z"
        else fehler "Hochladen nach $z fehlgeschlagen"; fi
      done < <(ziele)
    fi ;;

  liste)
    titel "Lokal ($LOKAL)"; ls -1t "$LOKAL"/*.gpg 2>/dev/null | sed 's/^/    /' || info "keine"
    while read -r z; do titel "$z"; rclone lsl "$z" 2>/dev/null | sort -k2,3r | sed 's/^/  /' || warn "nicht erreichbar"; done < <(ziele) ;;

  wiederherstellen)
    quelle=${2:-}
    if [ -z "$quelle" ]; then
      quelle=$(ls -1t "$LOKAL"/*.gpg 2>/dev/null | head -1 || true)
      if [ -z "$quelle" ]; then
        z=$(ziele | head -1); [ -n "$z" ] || stirb "Keine Sicherung gefunden. Erst 'cloud-einrichten' ausfuehren, wenn sie in der Cloud liegt."
        neu=$(rclone lsf "$z" | grep '\.gpg$' | sort | tail -1); [ -n "$neu" ] || stirb "Keine Sicherung in $z."
        rclone copy "$z/$neu" "$LOKAL" && quelle="$LOKAL/$neu"; ok "Aus $z geladen: $neu"
      fi
    elif [[ "$quelle" == *:* && ! -f "$quelle" ]]; then
      braucht rclone; rclone copy "$quelle" "$LOKAL"; quelle="$LOKAL/$(basename "$quelle")"
    fi
    quelle=$(datei_pfad "$quelle")
    info "Sicherung: $quelle"
    if [ -d "$TT_SIGN_DIR" ]; then
      alt="$TT_SIGN_DIR.vor-wiederherstellung-$(date +%Y%m%d-%H%M%S)"
      ja_nein "$TT_SIGN_DIR existiert. Nach $alt verschieben und wiederherstellen?" n || stirb "Abgebrochen."
      mv "$TT_SIGN_DIR" "$alt"
    fi
    pw=$(frage_geheim "Sicherungs-Passwort"); gpg_tmp
    gpg --batch --pinentry-mode loopback --passphrase-fd 3 -d "$quelle" 3<<<"$pw" 2>/dev/null | tar -C "$(dirname "$TT_SIGN_DIR")" -xzf - \
      || { rm -rf "$GNUPGHOME"; stirb "Entschluesseln fehlgeschlagen (Passwort falsch?)."; }
    rm -rf "$GNUPGHOME"
    ok "Wiederhergestellt nach $TT_SIGN_DIR"
    "$HERE/pruefen.sh" || true ;;

  *) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
