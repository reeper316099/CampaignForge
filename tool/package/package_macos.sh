#!/usr/bin/env bash
# Wraps the release .app in a disk image (DMG) with hdiutil, which ships with
# macOS. Run after `flutter build macos --release`. The app is signed with an
# "ad hoc" signature only (no developer identity), so Gatekeeper will warn.
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION="$(tool/package/version.sh)"
APP="build/macos/Build/Products/Release/campaign_forge.app"
OUT="dist/CampaignForge-${VERSION}-macos.dmg"
test -d "$APP"
mkdir -p dist
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
# ditto without extended attributes: codesign refuses files that carry them.
ditto --norsrc --noextattr "$APP" "$STAGE/Campaign Forge.app"
xattr -cr "$STAGE/Campaign Forge.app"
# Apple Silicon refuses to run unsigned code, so give it a local signature.
codesign --force --deep --sign - "$STAGE/Campaign Forge.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT"
hdiutil create -volname "Campaign Forge ${VERSION}" -srcfolder "$STAGE" \
  -fs HFS+ -format UDZO -ov "$OUT"
echo "$OUT"
