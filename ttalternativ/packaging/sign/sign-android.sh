#!/bin/bash
# Signiert APKs (apksigner) und AABs (jarsigner) unter Linux.
#   sign-android.sh <datei.apk|.aab> [...]
# Umgebung: ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
set -euo pipefail
if [ -z "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  echo "::warning::Kein Android-Keystore – Pakete behalten die Debug-Signatur."; exit 0
fi
ks=$(mktemp --suffix=.jks)
printf '%s' "$ANDROID_KEYSTORE_BASE64" | tr -d '\r"' | grep -v '^-----' | tr -d ' \n\t' | base64 -d > "$ks" 2>/dev/null || true
sp="${ANDROID_KEYSTORE_PASSWORD:-}"
if ! listing=$(keytool -list -v -keystore "$ks" -storepass "$sp" 2>/dev/null); then
  echo "::warning::ANDROID_KEYSTORE_BASE64 ist kein lesbarer Keystore (oder das Passwort stimmt nicht) – Pakete behalten die Debug-Signatur. Siehe docs/SIGNIERUNG.md."
  rm -f "$ks"; exit 0
fi
ANDROID_KEY_ALIAS="${ANDROID_KEY_ALIAS:-}"
if [ -z "$ANDROID_KEY_ALIAS" ]; then
  # Ohne Alias: den ersten Eintrag mit privatem Schlüssel nehmen
  ANDROID_KEY_ALIAS=$(printf '%s\n' "$listing" | awk -F': ' '/^Alias name:|^Aliasname:/{a=$2} /PrivateKeyEntry/{print a; exit}')
  if [ -z "$ANDROID_KEY_ALIAS" ]; then
    echo "::warning::Im Keystore wurde kein Schlüssel gefunden – Pakete behalten die Debug-Signatur."
    rm -f "$ks"; exit 0
  fi
  echo "Kein ANDROID_KEY_ALIAS gesetzt – verwende Schlüssel \"$ANDROID_KEY_ALIAS\"."
fi
ANDROID_KEYSTORE_PASSWORD="$sp"
bt=$(ls -d "${ANDROID_HOME:-$ANDROID_SDK_ROOT}"/build-tools/* | sort -V | tail -1)
for f in "$@"; do
  case "$f" in
    *.apk)
      "$bt/zipalign" -f -p 4 "$f" "$f.aligned" && mv "$f.aligned" "$f"
      "$bt/apksigner" sign --ks "$ks" --ks-pass "pass:$ANDROID_KEYSTORE_PASSWORD" \
        --ks-key-alias "$ANDROID_KEY_ALIAS" --key-pass "pass:${ANDROID_KEY_PASSWORD:-$ANDROID_KEYSTORE_PASSWORD}" "$f"
      "$bt/apksigner" verify --print-certs "$f" | head -3 ;;
    *.aab)
      zip -q -d "$f" 'META-INF/*' || true
      jarsigner -keystore "$ks" -storepass "$ANDROID_KEYSTORE_PASSWORD" \
        -keypass "${ANDROID_KEY_PASSWORD:-$ANDROID_KEYSTORE_PASSWORD}" -sigalg SHA256withRSA -digestalg SHA-256 "$f" "$ANDROID_KEY_ALIAS" ;;
  esac
done
rm -f "$ks"
