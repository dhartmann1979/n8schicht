#!/bin/bash
# Android-Release-Keystore erzeugen oder vorhandenen uebernehmen.
#   android.sh                       neuen Keystore erzeugen (RSA 4096, ~27 Jahre gueltig)
#   android.sh import <datei.jks>    vorhandenen Keystore uebernehmen (fragt Alias und Passwoerter)
# Ergebnis: ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
source "$(dirname "$0")/lib.sh"
braucht keytool base64
ablage_anlegen
ks="$QUELLEN/ttalternativ-release.jks"

titel "Android-Keystore"
if [ "${1:-}" = import ]; then
  src=$(datei_pfad "${2:?Keystore-Datei angeben}")
  sp=$(frage_geheim "Keystore-Passwort")
  keytool -list -keystore "$src" -storepass "$sp" | sed -n '1,12p'
  alias=$(frage "Alias des Release-Schluessels" "$(keytool -list -keystore "$src" -storepass "$sp" 2>/dev/null | awk -F, '/PrivateKeyEntry/ {print $1; exit}')")
  kp=$(frage_geheim "Schluessel-Passwort (leer = wie Keystore)"); kp=${kp:-$sp}
  cp "$src" "$ks"
else
  if [ -f "$ks" ] && ! ja_nein "Keystore existiert schon ($ks). Ueberschreiben? ACHTUNG: Mit neuem Schluessel lassen sich bereits installierte Apps nicht mehr aktualisieren." n; then
    stirb "Abgebrochen – vorhandener Keystore bleibt."
  fi
  rm -f "$ks"
  alias=ttalternativ
  name=$(frage "Name/Organisation im Zertifikat" "TTAlternativ")
  land=$(frage "Laendercode" "DE")
  sp=$(neues_passwort 32); kp=$sp   # PKCS12-Keystores erlauben nur ein Passwort
  keytool -genkeypair -keystore "$ks" -storetype PKCS12 -storepass "$sp" -keypass "$kp" \
    -alias "$alias" -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=$name, O=$name, C=$land" >/dev/null 2>&1
  ok "Keystore erzeugt: $ks"
fi

keytool -list -v -keystore "$ks" -storepass "$sp" -alias "$alias" | grep -E 'Eigent|Owner|SHA256:|Gültig|Valid' | head -4 | sed 's/^/    /'
keytool -exportcert -rfc -keystore "$ks" -storepass "$sp" -alias "$alias" > "$QUELLEN/android-zertifikat.pem" 2>/dev/null
secret_base64_aus_datei ANDROID_KEYSTORE_BASE64 "$ks"
secret_setzen ANDROID_KEYSTORE_PASSWORD "$sp"
secret_setzen ANDROID_KEY_ALIAS "$alias"
secret_setzen ANDROID_KEY_PASSWORD "$kp"
info "Paket-ID der App: $TT_ANDROID_APP_ID"
info "Fuer Google Play: diesen Schluessel als Upload-Schluessel verwenden (Play App Signing)."
