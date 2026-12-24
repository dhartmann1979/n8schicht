#!/bin/bash
# Signatur und Notarisierung von macOS-Paketen unter Linux mit rcodesign (apple-codesign).
#   sign-apple.sh app  <Pfad.app>        .app signieren (Hardened Runtime), notarisieren, stapeln
#   sign-apple.sh dmg  <Pfad.dmg>        DMG signieren, notarisieren, stapeln
# Umgebung:
#   APPLE_CERT_P12_BASE64 / APPLE_CERT_PASSWORD     Developer-ID-Zertifikat
#   APPLE_API_ISSUER / APPLE_API_KEY_ID / APPLE_API_PRIVATE_KEY   App-Store-Connect-API-Schluessel (Notarisierung)
# Ohne Zertifikat: ad-hoc-Signatur (macOS).
set -euo pipefail
mode=$1; target=$2
RC=${RCODESIGN:-rcodesign}
here=$(cd "$(dirname "$0")" && pwd)

notarize() {
  if [ -n "${APPLE_API_ISSUER:-}" ] && [ -n "${APPLE_API_KEY_ID:-}" ] && [ -n "${APPLE_API_PRIVATE_KEY:-}" ]; then
    local key json; key=$(mktemp --suffix=.p8); json=$(mktemp --suffix=.json)
    printf '%s\n' "$APPLE_API_PRIVATE_KEY" > "$key"
    $RC encode-app-store-connect-api-key -o "$json" "$APPLE_API_ISSUER" "$APPLE_API_KEY_ID" "$key"
    $RC notary-submit --api-key-file "$json" --wait --staple "$1"
    rm -f "$key" "$json"
  else
    echo "::warning::Keine App-Store-Connect-Daten – keine Notarisierung."
  fi
}

case "$mode" in
  app|dmg)
    if [ -n "${APPLE_CERT_P12_BASE64:-}" ]; then
      p12=$(mktemp --suffix=.p12); echo "$APPLE_CERT_P12_BASE64" | base64 -d > "$p12"
      if [ "$mode" = app ]; then
        $RC sign --p12-file "$p12" --p12-password "${APPLE_CERT_PASSWORD:-}" \
          --code-signature-flags runtime --entitlements-xml-file "$here/macos-entitlements.plist" "$target"
      else
        $RC sign --p12-file "$p12" --p12-password "${APPLE_CERT_PASSWORD:-}" "$target"
      fi
      rm -f "$p12"
      notarize "$target"
    else
      echo "::warning::Kein Apple-Zertifikat – ad-hoc-Signatur."
      [ "$mode" = app ] && $RC sign "$target" || true
    fi ;;
esac
