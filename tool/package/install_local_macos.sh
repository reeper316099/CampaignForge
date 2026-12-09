#!/usr/bin/env bash
# Builds the macOS app from this checkout and installs it to /Applications,
# replacing the old copy, then removes the build output copy.
# Quit Campaign Forge first, or this script asks it to quit.
set -euo pipefail
cd "$(dirname "$0")/../.."
APP_BUILT="build/macos/Build/Products/Release/campaign_forge.app"
DEST="/Applications/Campaign Forge.app"

flutter pub get
flutter build macos --release

# Ask a running copy to quit (it saves as you type), and wait for it.
osascript -e 'tell application "Campaign Forge" to quit' >/dev/null 2>&1 || true
for _ in $(seq 1 20); do pgrep -f "Campaign Forge.app/Contents/MacOS" >/dev/null || break; sleep 0.5; done
if pgrep -f "Campaign Forge.app/Contents/MacOS" >/dev/null; then
  echo "Campaign Forge is still running. Quit it and run this again." >&2
  exit 1
fi

rm -rf "$DEST"
ditto --norsrc --noextattr "$APP_BUILT" "$DEST"
xattr -cr "$DEST"
codesign --force --deep --sign - "$DEST"
rm -rf "$APP_BUILT"
echo "Installed: $DEST"
open -a "$DEST"
