#!/bin/bash
# Builds MagSleep.app into dist/. Usage: scripts/build-app.sh [version]
set -euo pipefail

trap 'echo "" >&2
      echo "build-app.sh failed at line $LINENO: $BASH_COMMAND" >&2' ERR

cd "$(dirname "$0")/.."
VERSION="${1:-$(sed -n 's/^VERSION[[:space:]]*?=[[:space:]]*//p' Makefile | head -1)}"
if [ -z "$VERSION" ]; then
    echo "error: no version given and no VERSION default found in Makefile" >&2
    exit 1
fi
export PATH="$HOME/.blood/bin:$PATH"

if ! command -v blood >/dev/null 2>&1; then
    echo "error: blood is not on PATH (expected Blood 0.0.30)" >&2
    exit 1
fi
BLOOD_VERSION_OUTPUT="$(blood --version 2>&1)"
if ! [[ "$BLOOD_VERSION_OUTPUT" =~ ^blood[[:space:]]+0\.0\.30([[:space:]]|$) ]]; then
    echo "error: Blood 0.0.30 is required (found: ${BLOOD_VERSION_OUTPUT%%$'\n'*})" >&2
    exit 1
fi

# Deterministic, commit-derived CFBundleVersion (see historical notes in
# Makefile/CHANGELOG): 14-digit UTC stamp of HEAD's commit time.
BUILD_EPOCH="$(git show -s --format=%ct HEAD 2>/dev/null || true)"
if [ -z "$BUILD_EPOCH" ]; then
    BUILD_EPOCH="${SOURCE_DATE_EPOCH:-}"
fi
if ! [[ "$BUILD_EPOCH" =~ ^[0-9]+$ ]]; then
    echo "error: cannot derive a deterministic CFBundleVersion (no git commit timestamp and SOURCE_DATE_EPOCH is unset)" >&2
    exit 1
fi
BUILD_NUMBER="$(TZ=UTC date -r "$BUILD_EPOCH" +%Y%m%d%H%M%S)"
DIST="dist"
APP="$DIST/MagSleep.app"

sign_sparkle_framework() {
    local framework="$1"
    shift
    local b="$framework/Versions/B"
    for item in \
        "$b/Autoupdate" \
        "$b/Updater.app" \
        "$b/XPCServices/Downloader.xpc" \
        "$b/XPCServices/Installer.xpc"; do
        codesign --force "$@" "$item"
    done
    codesign --force "$@" "$framework"
}

DIRTY_SUFFIX=""
if git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    && [ -n "$(git status --porcelain --untracked-files=all 2>/dev/null || true)" ]; then
    DIRTY_SUFFIX="-dirty"
fi

if ! xcode-select -p >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are missing. Install them with:" >&2
    echo "  xcode-select --install" >&2
    exit 1
fi

echo "macOS $(sw_vers -productVersion) · $(blood --version 2>&1 | head -1)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

blood build magsleep.app.main --target macos-arm64 --release --opt=z --lto=full -o "$APP/Contents/MacOS/MagSleep"
blood build magsleep.helper.main --target macos-arm64 --release --opt=z --lto=full -o "$APP/Contents/Resources/magsleep-helper"
blood build magsleep.agent.main --target macos-arm64 --release --opt=z --lto=full -o "$APP/Contents/Resources/magsleep-agent"

cp packaging/com.magsleep.helper.plist "$APP/Contents/Resources/"
cp packaging/MagSleep.sdef "$APP/Contents/Resources/"
cp packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp scripts/install-helper.sh scripts/uninstall-helper.sh scripts/uninstall-cleanup.sh "$APP/Contents/Resources/"
cp agent_notifications.txt "$APP/Contents/Resources/agent_notifications.txt"
chmod +x "$APP/Contents/Resources/"*.sh "$APP/Contents/Resources/magsleep-helper" "$APP/Contents/Resources/magsleep-agent"
HELPER_PLIST_SHA="$(shasum -a 256 "$APP/Contents/Resources/com.magsleep.helper.plist" | awk '{print $1}')"
if ! [[ "$HELPER_PLIST_SHA" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: could not hash the bundled LaunchDaemon plist (got '${HELPER_PLIST_SHA}'); refusing to build" >&2
    exit 1
fi
printf '%s' "$HELPER_PLIST_SHA" > "$APP/Contents/Resources/helper-plist-sha256.txt"

scripts/fetch-sparkle.sh
cp -R .build/sparkle/Sparkle.framework "$APP/Contents/Frameworks/"

 HELPER_REV="$(git log -1 --format=%h -- \
     blood/core blood/helper packaging/com.magsleep.helper.plist scripts/install-helper.sh scripts/uninstall-helper.sh 2>/dev/null || true)"
if [ -z "$HELPER_REV" ]; then
    HELPER_REV="unknown"
fi
printf '%s' "$HELPER_REV" > "$APP/Contents/Resources/helper-revision.txt"

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    BUILDER="github-actions"
    BUILD_SHA="${GITHUB_SHA:-unknown}"
else
    BUILDER="local"
    BUILD_SHA="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
fi
if [ -n "$DIRTY_SUFFIX" ] && [ "$BUILD_SHA" != "unknown" ]; then
    BUILD_SHA="${BUILD_SHA}${DIRTY_SUFFIX}"
fi
cat > "$APP/Contents/Resources/build-info.json" <<JSON
{
  "version": "$VERSION",
  "buildNumber": "$BUILD_NUMBER",
  "builtBy": "$BUILDER",
  "commit": "$BUILD_SHA"
}
JSON

sed -e "s/MAGSLEEP_VERSION/$VERSION/" -e "s/MAGSLEEP_BUILD/$BUILD_NUMBER/" \
    packaging/Info.plist > "$APP/Contents/Info.plist"

codesign --force --sign - -i com.magsleep.helper "$APP/Contents/Resources/magsleep-helper"
codesign --force --sign - -i com.magsleep.agent "$APP/Contents/Resources/magsleep-agent"
HELPER_CDHASH="$(codesign -dvvv "$APP/Contents/Resources/magsleep-helper" 2>&1 | sed -n 's/^CDHash=//p' | tr -d '[:space:]' || true)"
if ! [[ "$HELPER_CDHASH" =~ ^[0-9a-fA-F]{40,64}$ ]]; then
    echo "error: could not determine the signed helper's cdhash (got '${HELPER_CDHASH}'); refusing to build a bundle without the cdhash pin" >&2
    exit 1
fi
printf '%s' "$HELPER_CDHASH" > "$APP/Contents/Resources/helper-cdhash.txt"
sign_sparkle_framework "$APP/Contents/Frameworks/Sparkle.framework" --sign -
codesign --force --sign - "$APP"

if [ ! -x "$APP/Contents/MacOS/MagSleep" ]; then
    echo "build finished but $APP/Contents/MacOS/MagSleep is missing" >&2
    exit 1
fi

echo "built $APP (version $VERSION)"
