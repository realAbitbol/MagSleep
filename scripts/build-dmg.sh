#!/bin/bash
# Builds a drag-to-Applications MagSleep DMG into dist/.
# Usage: scripts/build-dmg.sh [version]
# Expects dist/MagSleep.app to already exist (run build-app.sh first).
set -euo pipefail

trap 'echo "" >&2
      echo "build-dmg.sh failed at line $LINENO: $BASH_COMMAND" >&2' ERR

cd "$(dirname "$0")/.."
VERSION="${1:-$(sed -n 's/^VERSION[[:space:]]*?=[[:space:]]*//p' Makefile | head -1)}"
if [ -z "$VERSION" ]; then
    echo "error: no version given and no VERSION default found in Makefile" >&2
    exit 1
fi
DIST="dist"
APP="$DIST/MagSleep.app"
DMG_NAME="MagSleep-${VERSION}"
DMG="$DIST/${DMG_NAME}.dmg"
TEMP_DMG="$DIST/${DMG_NAME}.temp.dmg"
VOLUME_NAME="MagSleep"
MOUNT_DIR=""

# Clean up the mounted image and temporary image on any failure path, so a
# retry never hits "resource busy" or leaves a stale image behind.
cleanup() {
    if [ -n "$MOUNT_DIR" ] && [ -d "$MOUNT_DIR" ]; then
        diskutil eject "$MOUNT_DIR" >/dev/null 2>&1 || diskutil unmount "$MOUNT_DIR" >/dev/null 2>&1 || true
    fi
    rm -f "$TEMP_DMG"
}
trap cleanup EXIT

if [ ! -d "$APP" ]; then
    echo "error: $APP not found — run scripts/build-app.sh first" >&2
    exit 1
fi

rm -f "$DMG" "$TEMP_DMG"
mkdir -p "$DIST"
APP_KB=$(du -sk "$APP" | awk '{print $1}')
SIZE_MB=$(( APP_KB / 1024 + 64 ))

# Build a writable image, populate it directly, then convert it to compressed UDZO.
diskutil image create blank --format RAW --size "${SIZE_MB}m" --volumeName "$VOLUME_NAME" "$TEMP_DMG" >/dev/null
ATTACH_OUTPUT=$(diskutil image attach "$TEMP_DMG")
MOUNT_DIR=$(printf '%s\n' "$ATTACH_OUTPUT" | awk '/\/Volumes\//{for (i = 1; i <= NF; i++) if ($i ~ /^\/Volumes\//) { print $i; exit }}')
if [ -z "${MOUNT_DIR:-}" ] || [ ! -d "$MOUNT_DIR" ]; then
    echo "error: failed to mount temporary image" >&2
    exit 1
fi

ditto "$APP" "$MOUNT_DIR/MagSleep.app"
ln -s /Applications "$MOUNT_DIR/Applications"

# Best-effort Finder view settings; skip quietly if osascript fails (CI/headless).
osascript <<EOF >/dev/null 2>&1 || true
tell application "Finder"
  tell disk "$VOLUME_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 760, 480}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 128
    set position of item "MagSleep.app" of container window to {140, 180}
    set position of item "Applications" of container window to {420, 180}
    update without registering applications
    delay 0.5
    close
  end tell
end tell
EOF

sync
diskutil eject "$MOUNT_DIR" >/dev/null
MOUNT_DIR=""

diskutil image create from --format UDZO "$TEMP_DMG" "$DMG" >/dev/null
rm -f "$TEMP_DMG"

echo "built $DMG"
