#!/bin/bash
# Assistent: fuehrt Schritt fuer Schritt durch die komplette Signier-Einrichtung.
#   tools/signierung/einrichten.sh
# Jeder Menuepunkt ruft eines der Einzelskripte auf; alles laesst sich beliebig oft wiederholen.
source "$(dirname "$0")/lib.sh"
H="$HERE"
pause() { read -r -p "  [Enter] weiter " _ <"$TTY"; }
datei_frage() { local f; f=$(frage "$1"); echo "${f/#\~/$HOME}"; }

menue() {
  clear 2>/dev/null || true
  printf '%sTTAlternativ – Signierung einrichten%s\n' "$C_H" "$C_0"
  printf '%sAblage: %s   Repository: %s%s\n\n' "$C_DIM" "$TT_SIGN_DIR" "$TT_REPO" "$C_0"
  cat <<TXT
   1  Werkzeuge pruefen/installieren
   2  GPG-Release-Schluessel erzeugen              (kostenlos, sofort)
   3  Android-Keystore erzeugen                    (kostenlos, sofort)
   4  Apple macOS: Schluessel + CSR / Zertifikat / API-Schluessel
   5  Alles pruefen
   6  Status (lokal und GitHub)
   7  Secrets zu GitHub hochladen
   8  Verschluesselte Sicherung (lokal + Google Drive/OneDrive)
   9  Pruef-Workflow auf GitHub starten
   0  Ende
TXT
}

while true; do
  menue; wahl=$(frage "Auswahl")
  case "$wahl" in
    1) "$H/werkzeuge.sh" || true ;;
    2) "$H/gpg.sh" || true ;;
    3) "$H/android.sh" || true ;;
    4) echo "   a) Schluessel + CSR erzeugen   b) .cer von Apple einlesen   c) API-Schluessel (.p8) fuer Notarisierung"
       case "$(frage "Schritt")" in
         a) "$H/apple.sh" csr macos || true ;;
         b) "$H/apple.sh" zertifikat macos "$(datei_frage 'Pfad zur .cer')" || true ;;
         c) "$H/apple.sh" api "$(datei_frage 'Pfad zur AuthKey_XXXX.p8')" || true ;;
       esac ;;
    5) "$H/pruefen.sh" || true ;;
    6) "$H/status.sh" || true ;;
    7) "$H/hochladen.sh" || true ;;
    8) echo "   a) Sicherung jetzt erstellen   b) Google Drive verbinden   c) OneDrive verbinden   d) Liste   e) Wiederherstellen"
        case "$(frage "Schritt")" in
          a) "$H/sicherung.sh" sichern || true ;;
          b) "$H/sicherung.sh" cloud-einrichten gdrive || true ;;
          c) "$H/sicherung.sh" cloud-einrichten onedrive || true ;;
          d) "$H/sicherung.sh" liste || true ;;
          e) "$H/sicherung.sh" wiederherstellen || true ;;
        esac ;;
    9) gh workflow run ttalternativ-signierung.yml --repo "$TT_REPO" && ok "Gestartet: https://github.com/$TT_REPO/actions/workflows/ttalternativ-signierung.yml" || true ;;
    0|q|"") exit 0 ;;
  esac
  pause
done
