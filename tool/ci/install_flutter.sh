#!/usr/bin/env bash
# Downloads one pinned Flutter SDK, verifies its SHA-256, and adds it to PATH.
# Checksums come from Flutter's releases_<os>.json for this exact version.
set -euo pipefail

VERSION="3.50.1"
BASE="https://storage.googleapis.com/flutter_infra_release/releases/stable"

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)
    ARCHIVE="linux/flutter_linux_${VERSION}-stable.tar.xz"
    SHA="4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678" ;;
  Darwin-arm64)
    ARCHIVE="macos/flutter_macos_arm64_${VERSION}-stable.zip"
    SHA="872883d49965e0cc1d8e477d2d87f2f45930d13f94b34889e53783586f04c715" ;;
  MINGW*-x86_64 | MSYS*-x86_64)
    ARCHIVE="windows/flutter_windows_${VERSION}-stable.zip"
    SHA="33c1e3d4dd08f1136ddb9c7976cfd2b0ab20296f1565b78ba176a4cbb4e140eb" ;;
  *)
    echo "No pinned Flutter build for $(uname -s) $(uname -m)" >&2
    exit 1 ;;
esac

WORK="${RUNNER_TEMP:-$(mktemp -d)}"
command -v cygpath >/dev/null && WORK="$(cygpath -u "$WORK")"
FILE="$WORK/$(basename "$ARCHIVE")"
curl -fsSL --retry 3 -o "$FILE" "$BASE/$ARCHIVE"

if command -v sha256sum >/dev/null; then
  echo "$SHA  $FILE" | sha256sum -c -
else
  echo "$SHA  $FILE" | shasum -a 256 -c -
fi

case "$FILE" in
  *.tar.xz) tar -xJf "$FILE" -C "$WORK" ;;
  *)
    # Git Bash on some Windows images has no unzip, and its tar is GNU tar
    # (cannot read zips). PowerShell can.
    if command -v unzip >/dev/null; then
      unzip -q "$FILE" -d "$WORK"
    else
      powershell -NoProfile -Command \
        "Expand-Archive -LiteralPath '$(cygpath -w "$FILE")' -DestinationPath '$(cygpath -w "$WORK")' -Force"
    fi ;;
esac

BIN="$WORK/flutter/bin"
command -v cygpath >/dev/null && BIN="$(cygpath -w "$BIN")"
echo "$BIN" >> "$GITHUB_PATH"
git config --global --add safe.directory '*'
