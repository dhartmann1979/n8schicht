#!/bin/bash
# Prueft alle vorbereiteten Signier-Secrets, ohne etwas zu veraendern.
#   pruefen.sh            prueft die Dateien in ~/TTAlternativ-Signierung/secrets
#   pruefen.sh --umgebung prueft Umgebungsvariablen (so laeuft es im GitHub-Workflow "Signierung pruefen")
# Rueckgabe 0 = alles Eingerichtete ist in Ordnung, 1 = mindestens ein Fehler.
[ "${1:-}" = --umgebung ] && export TT_AUS_UMGEBUNG=1
source "$(dirname "$0")/lib.sh"
set +e
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FEHLER=0; ZUSAMMENFASSUNG=()
merke() { ZUSAMMENFASSUNG+=("$1|$2"); }
schlecht() { fehler "$*"; FEHLER=1; GRUPPE_OK=0; }

# gruppe "Titel" "SECRET1 SECRET2 ..." "optionale Secrets"  -> 0 = vollstaendig, 1 = leer (ueberspringen), 2 = unvollstaendig
gruppe() {
  local titel=$1 pflicht=$2 n=0 fehlt=()
  titel "$titel"
  for s in $pflicht; do if hat_secret "$s"; then n=$((n+1)); else fehlt+=("$s"); fi; done
  if [ $n -eq 0 ]; then info "${C_DIM}nicht eingerichtet${C_0}"; merke "$titel" "– nicht eingerichtet"; return 1; fi
  if [ ${#fehlt[@]} -gt 0 ]; then schlecht "Unvollstaendig, es fehlen: ${fehlt[*]}"; merke "$titel" "✘ unvollstaendig"; return 2; fi
  GRUPPE_OK=1; return 0
}
abschluss() { if [ "$GRUPPE_OK" = 1 ]; then merke "$1" "✔ in Ordnung"; else merke "$1" "✘ Fehler"; fi; }

p12_oeffnen() { # base64-secret passwort-secret ausgabe.pem
  secret "$1" | base64 -d > "$T/x.p12" 2>/dev/null || { schlecht "$1 ist kein gueltiges Base64"; return 1; }
  export P12PW; P12PW=$(secret "$2")
  openssl pkcs12 -in "$T/x.p12" -passin env:P12PW -nokeys -clcerts -out "$3" 2>/dev/null \
    || openssl pkcs12 -legacy -in "$T/x.p12" -passin env:P12PW -nokeys -clcerts -out "$3" 2>/dev/null \
    || { schlecht "$1 laesst sich mit $2 nicht oeffnen (falsches Passwort?)"; return 1; }
  openssl pkcs12 -in "$T/x.p12" -passin env:P12PW -nocerts -nodes 2>/dev/null | grep -q "PRIVATE KEY" \
    || openssl pkcs12 -legacy -in "$T/x.p12" -passin env:P12PW -nocerts -nodes 2>/dev/null | grep -q "PRIVATE KEY" \
    || { schlecht "$1 enthaelt keinen privaten Schluessel"; return 1; }
  ok "PKCS#12 oeffnet, privater Schluessel enthalten"
}
zert_zeigen() { # pem
  openssl x509 -in "$1" -noout -subject -enddate -nameopt oneline 2>/dev/null | sed 's/^/    /'
  openssl x509 -in "$1" -noout -checkend 0 >/dev/null 2>&1 || { schlecht "Zertifikat ist abgelaufen"; return; }
  openssl x509 -in "$1" -noout -checkend $((30*86400)) >/dev/null 2>&1 || warn "Zertifikat laeuft in weniger als 30 Tagen ab"
}

# ---------------------------------------------------------------- GPG
if gruppe "GPG (Pruefsummen, Linux)" "GPG_PRIVATE_KEY"; then
  export GNUPGHOME="$T/gnupg"; mkdir -m 700 "$GNUPGHOME"
  if secret GPG_PRIVATE_KEY | gpg --batch --import 2>/dev/null; then
    gpg --batch --list-secret-keys --with-colons | awk -F: '/^uid/ {print "    " $10} /^sec/ && $7 {print "    gueltig bis: " strftime("%Y-%m-%d", $7)}'
    echo probe > "$T/p"
    if gpg --batch --yes --pinentry-mode loopback --passphrase "$(secret GPG_PASSPHRASE)" --armor --detach-sign "$T/p" 2>/dev/null; then ok "Probesignatur mit Passphrase erfolgreich"
    else schlecht "Signieren schlaegt fehl (GPG_PASSPHRASE falsch?)"; fi
  else schlecht "GPG_PRIVATE_KEY laesst sich nicht importieren"; fi
  unset GNUPGHOME; abschluss "GPG"
fi

# ---------------------------------------------------------------- Android
if gruppe "Android" "ANDROID_KEYSTORE_BASE64 ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_ALIAS"; then
  if ! command -v keytool >/dev/null; then warn "keytool fehlt – Android uebersprungen"; merke Android "? keytool fehlt"; else
    secret ANDROID_KEYSTORE_BASE64 | base64 -d > "$T/a.jks" 2>/dev/null || schlecht "ANDROID_KEYSTORE_BASE64 ist kein gueltiges Base64"
    sp=$(secret ANDROID_KEYSTORE_PASSWORD); al=$(secret ANDROID_KEY_ALIAS); kp=$(secret ANDROID_KEY_PASSWORD); kp=${kp:-$sp}
    if keytool -list -keystore "$T/a.jks" -storepass "$sp" -alias "$al" >/dev/null 2>&1; then
      ok "Keystore oeffnet, Alias '$al' vorhanden"
      keytool -list -v -keystore "$T/a.jks" -storepass "$sp" -alias "$al" 2>/dev/null | grep -E 'SHA256:|(Gültig|Valid).*(bis|until)' | head -2 | sed 's/^\s*/    /'
      if keytool -list -keystore "$T/a.jks" -storepass "$sp" 2>/dev/null | grep -qi 'type: PKCS12'; then
        # PKCS12 kennt nur ein Passwort; apksigner verlangt dann Schluessel-Passwort = Keystore-Passwort
        [ "$kp" = "$sp" ] && ok "Schluessel-Passwort stimmt (PKCS12)" || schlecht "PKCS12-Keystore: ANDROID_KEY_PASSWORD muss gleich ANDROID_KEYSTORE_PASSWORD sein (oder leer)"
      else
        keytool -certreq -keystore "$T/a.jks" -storepass "$sp" -alias "$al" -keypass "$kp" -file "$T/a.csr" >/dev/null 2>&1 \
          && ok "Schluessel-Passwort stimmt" || schlecht "ANDROID_KEY_PASSWORD stimmt nicht"
      fi
    else schlecht "Keystore oeffnet nicht oder Alias '$al' fehlt (Passwort/Alias pruefen)"; fi
    abschluss "Android"
  fi
fi

# ---------------------------------------------------------------- macOS
if gruppe "macOS – Developer ID" "APPLE_CERT_P12_BASE64 APPLE_CERT_PASSWORD"; then
  if p12_oeffnen APPLE_CERT_P12_BASE64 APPLE_CERT_PASSWORD "$T/m.pem"; then
    zert_zeigen "$T/m.pem"
    openssl x509 -in "$T/m.pem" -noout -subject | grep -q "Developer ID Application" && ok "Typ: Developer ID Application" || schlecht "Kein 'Developer ID Application'-Zertifikat (fuer Verteilung ausserhalb des App Store noetig)"
  fi
  abschluss "macOS (Zertifikat)"
fi
if gruppe "macOS – Notarisierung (API-Schluessel)" "APPLE_API_ISSUER APPLE_API_KEY_ID APPLE_API_PRIVATE_KEY"; then
  secret APPLE_API_PRIVATE_KEY > "$T/k.p8"
  openssl pkey -in "$T/k.p8" -noout 2>/dev/null && ok "API-Schluessel (.p8) ist gueltig" || schlecht "APPLE_API_PRIVATE_KEY ist kein gueltiger Schluessel"
  [[ "$(secret APPLE_API_ISSUER)" =~ ^[0-9a-f-]{36}$ ]] && ok "Issuer-ID hat UUID-Format" || schlecht "APPLE_API_ISSUER ist keine UUID"
  [[ "$(secret APPLE_API_KEY_ID)" =~ ^[A-Z0-9]{10}$ ]] && ok "Key-ID hat das richtige Format" || warn "APPLE_API_KEY_ID hat nicht das uebliche 10-Zeichen-Format"
  abschluss "macOS (Notarisierung)"
fi

titel "Zusammenfassung"
for z in "${ZUSAMMENFASSUNG[@]}"; do printf '  %-40s %s\n' "${z%%|*}" "${z#*|}"; done
if [ "${TT_AUS_UMGEBUNG:-0}" = 1 ] && [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  { echo "### Signier-Secrets"; echo; echo '| Bereich | Status |'; echo '|---|---|'
    for z in "${ZUSAMMENFASSUNG[@]}"; do echo "| ${z%%|*} | ${z#*|} |"; done; } >> "$GITHUB_STEP_SUMMARY"
fi
exit $FEHLER
