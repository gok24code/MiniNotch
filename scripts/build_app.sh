#!/usr/bin/env bash
# Builds a release binary and assembles an ad-hoc signed MiniNotch.app in ./build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/MiniNotch.app"
cd "$ROOT"

BUILD_FLAGS=()
if [[ -n "${SWIFT_SCRATCH_PATH:-}" ]]; then
    BUILD_FLAGS+=(--scratch-path "$SWIFT_SCRATCH_PATH")
fi
if [[ -n "${SWIFT_CACHE_PATH:-}" ]]; then
    BUILD_FLAGS+=(--cache-path "$SWIFT_CACHE_PATH")
fi
if [[ -n "${SWIFT_CONFIG_PATH:-}" ]]; then
    BUILD_FLAGS+=(--config-path "$SWIFT_CONFIG_PATH")
fi
if [[ -n "${SWIFT_SECURITY_PATH:-}" ]]; then
    BUILD_FLAGS+=(--security-path "$SWIFT_SECURITY_PATH")
fi
if [[ "${SWIFT_DISABLE_SANDBOX:-0}" == "1" ]]; then
    BUILD_FLAGS+=(--disable-sandbox)
fi

swift build -c release ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"} --show-bin-path)"

STAGE_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/mininotch_app.XXXXXX")"
trap 'rm -rf "$STAGE_ROOT"' EXIT
STAGE_APP="$STAGE_ROOT/MiniNotch.app"

mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"
cp "$BIN_DIR/MiniNotch" "$STAGE_APP/Contents/MacOS/MiniNotch"
# Regenerate with `swift scripts/make_icon.swift`.
cp "$ROOT/Resources/AppIcon.icns" "$STAGE_APP/Contents/Resources/AppIcon.icns"

cat > "$STAGE_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>MiniNotch</string>
    <key>CFBundleIdentifier</key><string>com.stark.mininotch</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleName</key><string>MiniNotch</string>
    <key>CFBundleDisplayName</key><string>MiniNotch</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.2.0</string>
    <key>CFBundleVersion</key><string>3</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSCameraUsageDescription</key><string>MiniNotch uses the camera only while the mirror is open.</string>
    <key>NSAppleEventsUsageDescription</key><string>MiniNotch controls Music and Spotify playback from the notch media bar.</string>
    <key>NSCalendarsUsageDescription</key><string>MiniNotch displays upcoming meetings and join links in the notch.</string>
    <key>NSCalendarsFullAccessUsageDescription</key><string>MiniNotch displays upcoming meetings and join links in the notch.</string>
</dict>
</plist>
PLIST
plutil -lint "$STAGE_APP/Contents/Info.plist" >/dev/null

xattr -cr "$STAGE_APP"
codesign --force --deep -s - "$STAGE_APP"
codesign --verify --strict "$STAGE_APP"

mkdir -p "$ROOT/build"
rm -rf "$APP"
ditto "$STAGE_APP" "$APP"

echo "Built $APP"
