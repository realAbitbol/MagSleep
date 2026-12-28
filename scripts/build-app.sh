#!/bin/bash
# Builds MagSleep.app into dist/. Usage: scripts/build-app.sh [version]
set -euo pipefail

trap 'echo "" >&2
      echo "build-app.sh failed at line $LINENO: $BASH_COMMAND" >&2' ERR

cd "$(dirname "$0")/.."
VERSION="${1:-1.0.0}"
# Timestamp-derived: unique per build, and monotonically increasing for Sparkle.
# It also guarantees two builds of the same commit differ byte-for-byte, so the
# release artifacts are NOT reproducible — provenance is established by the
# Sigstore attestation in .github/workflows/release.yml, not by rebuilding.
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
DIST="dist"
APP="$DIST/MagSleep.app"

if ! xcode-select -p >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are missing. Install them with:" >&2
    echo "  xcode-select --install" >&2
    exit 1
fi

echo "macOS $(sw_vers -productVersion) · $(blood --version 2>&1 | head -1)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

blood build magsleep.app.main --target macos-arm64 -o "$APP/Contents/MacOS/MagSleep"
blood build magsleep.helper.main --target macos-arm64 -o "$APP/Contents/Resources/magsleep-helper"

cp packaging/com.magsleep.helper.plist "$APP/Contents/Resources/"
cp packaging/MagSleep.sdef "$APP/Contents/Resources/"
cp packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp scripts/install-helper.sh scripts/uninstall-helper.sh "$APP/Contents/Resources/"
chmod +x "$APP/Contents/Resources/"*.sh "$APP/Contents/Resources/magsleep-helper"

scripts/fetch-sparkle.sh
cp -R .build/sparkle/Sparkle.framework "$APP/Contents/Frameworks/"

HELPER_REV="$(git log -1 --format=%h -- \
    blood/core blood/helper packaging/com.magsleep.helper.plist scripts/install-helper.sh 2>/dev/null || true)"
if [ -z "$HELPER_REV" ]; then
    HELPER_REV="unknown"
fi
printf '%s' "$HELPER_REV" > "$APP/Contents/Resources/helper-revision.txt"

# Build provenance: who built this app. In CI this records the GitHub Actions
# run URL + commit, so a published DMG can be traced back to the exact workflow
# run that produced it (the "built by GitHub, not locally" proof). Written
# before codesign so the Resources seal covers it. A local build is labeled
# "local" — deliberately distinct from a CI build.
if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    BUILDER="github-actions"
    RUN_URL="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-unknown}/actions/runs/${GITHUB_RUN_ID:-unknown}"
    BUILD_SHA="${GITHUB_SHA:-unknown}"
    BUILD_REF="${GITHUB_REF_NAME:-}"
else
    BUILDER="local"
    RUN_URL=""
    BUILD_SHA="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    BUILD_REF=""
fi
cat > "$APP/Contents/Resources/build-info.json" <<JSON
{
  "version": "$VERSION",
  "buildNumber": "$BUILD_NUMBER",
  "builtBy": "$BUILDER",
  "commit": "$BUILD_SHA",
  "ref": "$BUILD_REF",
  "workflowRunURL": "$RUN_URL"
}
JSON

sed -e "s/MAGSLEEP_VERSION/$VERSION/" -e "s/MAGSLEEP_BUILD/$BUILD_NUMBER/" \
    packaging/Info.plist > "$APP/Contents/Info.plist"

codesign --force --sign - -i com.magsleep.helper "$APP/Contents/Resources/magsleep-helper"
HELPER_CDHASH="$(codesign -dvvv "$APP/Contents/Resources/magsleep-helper" 2>&1 | sed -n 's/^CDHash=//p')"
if [ -n "$HELPER_CDHASH" ]; then
    printf '%s' "$HELPER_CDHASH" > "$APP/Contents/Resources/helper-cdhash.txt"
fi
codesign --force --sign - --deep "$APP"

if [ ! -x "$APP/Contents/MacOS/MagSleep" ]; then
    echo "build finished but $APP/Contents/MacOS/MagSleep is missing" >&2
    exit 1
fi

echo "built $APP (version $VERSION)"
