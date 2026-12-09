#!/usr/bin/env bash
# Prints the app version from pubspec.yaml (the part before the "+").
set -euo pipefail
sed -n 's/^version: \([0-9][0-9.]*\).*/\1/p' "$(dirname "$0")/../../pubspec.yaml"
