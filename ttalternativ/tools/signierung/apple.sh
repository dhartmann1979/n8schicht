#!/bin/bash
# Apple-Signierung (macOS Developer ID) komplett unter Linux vorbereiten.
#   apple.sh csr macos                     privaten Schluessel + Zertifikatsanfrage (CSR) erzeugen
#   apple.sh zertifikat macos <datei.cer>  von Apple geladenes Zertifikat mit dem Schluessel zur .p12 buendeln
#   apple.sh api <AuthKey_XXXX.p8>             App-Store-Connect-API-Schluessel fuer die Notarisierung uebernehmen
# Voraussetzung: Mitgliedschaft im Apple Developer Program.
source "$(dirname "$0")/lib.sh"
braucht openssl base64 python3
ablage_anlegen

typ_pruefen() { case "${1:-}" in macos) ;; *) stirb "Typ muss 'macos' sein." ;; esac; }

titel "Apple-Signierung"
case "${1:-}" in
  csr)
    typ_pruefen "${2:-}"; typ=$2
    key="$QUELLEN/apple-$typ-key.pem"; csr="$QUELLEN/apple-$typ.csr"
    if [ -f "$key" ] && ! ja_nein "Schluessel $key existiert schon. Neuen erzeugen?" n; then
      info "Behalte vorhandenen Schluessel."
    else
      openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$key" 2>/dev/null
      ok "Privater Schluessel: $key"
    fi
    mail=$(frage "E-Mail Ihres Apple-Developer-Kontos")
    name=$(frage "Name (wie im Apple-Konto)")
    openssl req -new -key "$key" -out "$csr" -subj "/emailAddress=$mail/CN=$name/C=DE"
    ok "Zertifikatsanfrage: $csr"
    if [ "$typ" = macos ]; then art="Developer ID Application"; else art="Apple Distribution"; fi
    cat <<TXT

    Naechster Schritt im Browser:
      https://developer.apple.com/account/resources/certificates/add
      -> Typ "$art" waehlen ${C_DIM}(bei Developer ID: Profiltyp "G2 Sub-CA")${C_0}
      -> Datei hochladen: $csr
      -> Zertifikat (.cer) herunterladen, dann:
         tools/signierung/apple.sh zertifikat $typ ~/Downloads/<datei>.cer
TXT
    ;;
  zertifikat)
    typ_pruefen "${2:-}"; typ=$2; cer=$(datei_pfad "${3:?.cer-Datei angeben}")
    key="$QUELLEN/apple-$typ-key.pem"; [ -f "$key" ] || stirb "Kein Schluessel $key – zuerst 'apple.sh csr $typ' ausfuehren."
    pem="$QUELLEN/apple-$typ-cert.pem"
    openssl x509 -inform der -in "$cer" -out "$pem" 2>/dev/null || openssl x509 -in "$cer" -out "$pem"
    [ "$(openssl x509 -in "$pem" -noout -pubkey | sha256sum)" = "$(openssl pkey -in "$key" -pubout | sha256sum)" ] \
      || stirb "Zertifikat passt nicht zum Schluessel $key (anderer CSR verwendet?)."
    subj=$(openssl x509 -in "$pem" -noout -subject -nameopt multiline | awk -F' = ' '/commonName/ {print $2}')
    info "Zertifikat: $subj"; openssl x509 -in "$pem" -noout -enddate | sed 's/^/    /'
    case "$typ:$subj" in
      macos:"Developer ID Application:"*|ios:"Apple Distribution:"*|ios:"iPhone Distribution:"*) ok "Zertifikatstyp passt" ;;
      *) warn "Unerwarteter Zertifikatstyp fuer $typ: '$subj'" ;;
    esac
    pw=$(neues_passwort 32); p12="$QUELLEN/apple-$typ.p12"
    # 3DES/SHA1 statt AES: wird von rcodesign und allen Apple-Werkzeugen sicher gelesen
    openssl pkcs12 -export -inkey "$key" -in "$pem" -name "$subj" -out "$p12" -passout "pass:$pw" \
      -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
    ok "PKCS#12: $p12"
    if [ "$typ" = macos ]; then secret_base64_aus_datei APPLE_CERT_P12_BASE64 "$p12"; secret_setzen APPLE_CERT_PASSWORD "$pw"
    else secret_base64_aus_datei IOS_CERT_P12_BASE64 "$p12"; secret_setzen IOS_CERT_PASSWORD "$pw"; fi ;;
  api)
    p8=$(datei_pfad "${2:?AuthKey_XXXX.p8 angeben}")
    openssl pkey -in "$p8" -noout 2>/dev/null || stirb "Keine gueltige .p8-Schluesseldatei."
    kid=$(basename "$p8" | sed -n 's/^AuthKey_\([A-Z0-9]*\)\.p8$/\1/p')
    kid=$(frage "Key-ID" "$kid")
    iss=$(frage "Issuer-ID (App Store Connect › Benutzer und Zugriff › Integrationen, oben)")
    [[ "$iss" =~ ^[0-9a-f-]{36}$ ]] || warn "Issuer-ID sieht nicht wie eine UUID aus."
    cp "$p8" "$QUELLEN/AuthKey_$kid.p8"
    secret_setzen_datei APPLE_API_PRIVATE_KEY "$p8"
    secret_setzen APPLE_API_KEY_ID "$kid"
    secret_setzen APPLE_API_ISSUER "$iss" ;;
  *) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
