#!/bin/bash
# Erstellt SHA256SUMS und signiert alle Release-Dateien mit GPG (Linux-Pakete, Prüfsummen).
#   sign-checksums.sh <release-verzeichnis>
# Umgebung: GPG_PRIVATE_KEY (ASCII-armored), GPG_PASSPHRASE
set -euo pipefail
cd "$1"
sha256sum -- * | grep -v -E '\.asc$|SHA256SUMS' > SHA256SUMS
if [ -z "${GPG_PRIVATE_KEY:-}" ]; then echo "::warning::Kein GPG-Schluessel – nur Pruefsummen."; exit 0; fi
export GNUPGHOME=$(mktemp -d)
echo "$GPG_PRIVATE_KEY" | gpg --batch --import
for f in SHA256SUMS *.AppImage *.deb *.tar.gz; do
  [ -f "$f" ] || continue
  gpg --batch --yes --pinentry-mode loopback --passphrase "${GPG_PASSPHRASE:-}" --armor --detach-sign "$f"
done
if ls *.deb >/dev/null 2>&1 && command -v dpkg-sig >/dev/null; then
  dpkg-sig --sign builder -g "--batch --pinentry-mode loopback --passphrase ${GPG_PASSPHRASE:-}" *.deb || true
fi
gpg --armor --export > TTAlternativ-signing-key.asc
