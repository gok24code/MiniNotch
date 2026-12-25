#!/usr/bin/env bash
# Builds MiniNotch.app and packages a compressed drag-to-Applications MiniNotch.dmg in ./build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/MiniNotch.app"
DMG="$ROOT/build/MiniNotch.dmg"
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/mininotch_dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT

bash "$ROOT/scripts/build_app.sh"

mkdir -p "$ROOT/build"
rm -f "$DMG"
ditto "$APP" "$STAGING/MiniNotch.app"
xattr -cr "$STAGING/MiniNotch.app"
codesign --force --deep -s - "$STAGING/MiniNotch.app"
codesign --verify --strict "$STAGING/MiniNotch.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
    -volname "MiniNotch" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG"

echo "Built $DMG"
