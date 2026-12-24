#!/bin/bash
# Macht aus dem Flutter-Bundle tar.gz, .deb, .rpm, AppImage und legt install.sh dazu.
#   packaging/linux/build-packages.sh <version> <ausgabeverzeichnis>
set -euo pipefail
ver=$1; out=$(realpath -m "$2"); mkdir -p "$out"
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
bundle="$root/app/build/linux/x64/release/bundle"; appid=de.tafkardarso.ttalternativ
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
umask 022

symbole() { # ziel: Icons, Starter und Metadaten unter usr/share
  local s="$1/usr/share" i="$root/app/assets/icon/hicolor"
  for g in 48 128 256 512; do install -Dm644 "$i/$g.png" "$s/icons/hicolor/${g}x$g/apps/$appid.png"; done
  install -Dm644 "$i/scalable.svg" "$s/icons/hicolor/scalable/apps/$appid.svg"
  install -Dm644 "$i/symbolic.svg" "$s/icons/hicolor/symbolic/apps/$appid-symbolic.svg"
  install -Dm644 "$here/$appid.desktop" "$s/applications/$appid.desktop"
  install -Dm644 "$here/$appid.metainfo.xml" "$s/metainfo/$appid.metainfo.xml"
}

# 1) Portabel; Rechte vorher geradeziehen
cp -r "$bundle" "$work/TTAlternativ"
chmod -R u+rwX,go+rX,go-w "$work/TTAlternativ"
tar -C "$work" --owner=0 --group=0 -czf "$out/TTAlternativ-$ver-linux-x86_64.tar.gz" TTAlternativ

# 2) Debian
deb="$work/deb"; mkdir -p "$deb/DEBIAN" "$deb/opt" "$deb/usr/bin"
cp -r "$work/TTAlternativ" "$deb/opt/ttalternativ"
ln -s /opt/ttalternativ/ttalternativ "$deb/usr/bin/ttalternativ"
symbole "$deb"
cat > "$deb/DEBIAN/control" <<CTRL
Package: ttalternativ
Version: $ver
Section: sound
Priority: optional
Architecture: amd64
Depends: libgtk-3-0 | libgtk-3-0t64, libasound2 | libasound2t64
Recommends: udisks2, libglib2.0-bin, policykit-1 | pkexec
Maintainer: Tafkardarso <noreply@github.com>
Homepage: https://github.com/dhartmann1979/n8schicht/tree/main/ttalternativ
Description: Inhalte und Stift bequem verwalten
 Inoffizielle Verwaltung fuer den tiptoi-Stift: Katalog mit Vorschaubildern,
 Stiftdetails, Firmware und eigene Alben.
CTRL
dpkg-deb --root-owner-group --build "$deb" "$out/ttalternativ_${ver}_amd64.deb"

# 3) RPM
if command -v rpmbuild >/dev/null; then
  r="$work/rpm"; mkdir -p "$r"/{BUILD,RPMS,SPECS}
  cat > "$r/SPECS/t.spec" <<SPEC
Name: ttalternativ
Version: $(printf '%s' "$ver" | tr '-' '~')
Release: 1
Summary: Inhalte und Stift bequem verwalten
License: GPL-3.0-only
URL: https://github.com/dhartmann1979/n8schicht
BuildArch: x86_64
AutoReqProv: no
Requires: gtk3
%description
Inoffizielle Verwaltung fuer den tiptoi-Stift.
%install
mkdir -p %{buildroot}
cp -a $deb/opt $deb/usr %{buildroot}/
%files
/opt/ttalternativ
/usr/bin/ttalternativ
/usr/share/applications/$appid.desktop
/usr/share/metainfo/$appid.metainfo.xml
/usr/share/icons/hicolor/*/apps/$appid*
SPEC
  rpmbuild --quiet --define "_topdir $r" --define "_build_id_links none" --define "__strip /bin/true" --define "debug_package %{nil}" -bb "$r/SPECS/t.spec"
  cp "$r"/RPMS/x86_64/*.rpm "$out/ttalternativ-${ver}-1.x86_64.rpm"
fi

# 4) AppImage
dir="$work/TTAlternativ.AppDir"; mkdir -p "$dir/usr"
cp -r "$work/TTAlternativ" "$dir/usr/bin"; symbole "$dir"
cp "$here/$appid.desktop" "$root/app/assets/icon/hicolor/256.png" "$dir/"; mv "$dir/256.png" "$dir/$appid.png"
printf '#!/bin/sh\nexec "$(dirname "$(readlink -f "$0")")/usr/bin/ttalternativ" "$@"\n' > "$dir/AppRun"; chmod 755 "$dir/AppRun"
tool="${APPIMAGETOOL:-$work/appimagetool}"
if [ ! -x "$tool" ]; then
  curl -fsSL -o "$tool" https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage; chmod +x "$tool"
fi
ARCH=x86_64 "$tool" --appimage-extract-and-run -n "$dir" "$out/TTAlternativ-$ver-x86_64.AppImage"
install -m755 "$here/install.sh" "$out/ttalternativ-install.sh"
ls -l "$out"
