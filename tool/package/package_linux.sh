#!/usr/bin/env bash
# Makes a .tar.gz of the release bundle and a .deb (Debian, Ubuntu and friends).
# Run after `flutter build linux --release`. Needs dpkg-deb and tar.
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION="$(tool/package/version.sh)"
BUNDLE="build/linux/x64/release/bundle"
test -x "$BUNDLE/campaign_forge"
mkdir -p dist

# 1. Portable archive: unpack anywhere and run ./campaign_forge.
TAR="dist/CampaignForge-${VERSION}-linux-x64.tar.gz"
tar -C "$BUNDLE" --transform 's,^\.,CampaignForge,' -czf "$TAR" .

# 2. Debian package: files go to /opt/campaign-forge, with a launcher in
#    /usr/bin and a menu entry.
ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
install -d "$ROOT/opt/campaign-forge" "$ROOT/usr/bin" \
  "$ROOT/usr/share/applications" "$ROOT/usr/share/icons/hicolor/512x512/apps" \
  "$ROOT/DEBIAN"
cp -R "$BUNDLE/." "$ROOT/opt/campaign-forge/"
ln -s /opt/campaign-forge/campaign_forge "$ROOT/usr/bin/campaign-forge"
cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png \
  "$ROOT/usr/share/icons/hicolor/512x512/apps/campaign-forge.png"
cat > "$ROOT/usr/share/applications/campaign-forge.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Campaign Forge
Comment=Offline campaign manager for tabletop RPGs
Exec=/usr/bin/campaign-forge
Icon=campaign-forge
Categories=Game;Utility;
Terminal=false
DESKTOP
SIZE="$(du -sk "$ROOT/opt" | cut -f1)"
cat > "$ROOT/DEBIAN/control" <<CONTROL
Package: campaign-forge
Version: ${VERSION}
Section: games
Priority: optional
Architecture: amd64
Installed-Size: ${SIZE}
Depends: libgtk-3-0t64 | libgtk-3-0, libstdc++6
Maintainer: Campaign Forge <noreply@example.invalid>
Description: Offline campaign manager for tabletop RPGs
 Keeps campaigns as plain Markdown files, with a copy-and-paste loop for any AI.
CONTROL
DEB="dist/campaign-forge_${VERSION}_amd64.deb"
dpkg-deb --root-owner-group --build "$ROOT" "$DEB"
dpkg-deb --info "$DEB"
dpkg-deb --contents "$DEB" > "$ROOT/contents.txt"
head -20 "$ROOT/contents.txt"
