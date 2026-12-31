#!/bin/bash
# Notarizes dist/MagSleep.app if a Developer ID certificate is available.
#
# Notarization requires an Apple Developer Program membership (paid, $99/yr)
# and the notarytool credentials stored via:
#   xcrun notarytool store-credentials "notarytool" --apple-id ... --team-id ... --password ...
#
# Without a Developer ID cert this script exits 0 and prints guidance, so
# `make notarize` is safe to run on any machine.
set -euo pipefail

cd "$(dirname "$0")/.."
APP="dist/MagSleep.app"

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

if [ ! -d "$APP" ]; then
    echo "error: $APP not found — run scripts/build-app.sh first" >&2
    exit 1
fi

IDENTITY=$(security find-identity -p codesigning -v 2>/dev/null \
    | grep "Developer ID Application" | head -1 || true)

if [ -z "$IDENTITY" ]; then
    echo "No Developer ID certificate found."
    echo "Notarization requires an Apple Developer Program membership (\$99/year)."
    echo "Skipping — the app remains ad-hoc signed. Install from source with 'make install'."
    exit 0
fi

# `security find-identity` prints `  1) <40-hex SHA1> "Developer ID Application: Name (TEAMID)"`.
# codesign wants the quoted common name, not the list prefix, hash or quotes.
CERT_NAME=$(printf '%s\n' "$IDENTITY" \
    | sed -E 's/^[^"]*"//' \
    | sed -E 's/"[[:space:]]*$//')
if [ -z "$CERT_NAME" ] || [ "$CERT_NAME" = "$IDENTITY" ]; then
    echo "error: could not parse a Developer ID Application identity from security find-identity output: $IDENTITY" >&2
    exit 1
fi

echo "Signing with Developer ID: $CERT_NAME"
# Preserve the helper's bundle identifier so its cdhash stays stable across the
# bundle-level sign below.
codesign --force --options runtime --sign "$CERT_NAME" -i com.magsleep.helper "$APP/Contents/Resources/magsleep-helper"
codesign --force --options runtime --sign "$CERT_NAME" -i com.magsleep.agent "$APP/Contents/Resources/magsleep-agent"
# Re-pin the helper's cdhash after Developer ID signing, before the bundle-level
# sign seals Resources: install-helper.sh verifies the installed helper
# against this pin, and the ad-hoc pin from build-app.sh no longer matches.
HELPER_CDHASH="$(codesign -dvvv "$APP/Contents/Resources/magsleep-helper" 2>&1 | sed -n 's/^CDHash=//p' | tr -d '[:space:]' || true)"
if ! [[ "$HELPER_CDHASH" =~ ^[0-9a-fA-F]{40,64}$ ]]; then
    echo "error: could not determine the notarized helper's cdhash (got '${HELPER_CDHASH}')" >&2
    exit 1
fi
printf '%s' "$HELPER_CDHASH" > "$APP/Contents/Resources/helper-cdhash.txt"
sign_sparkle_framework "$APP/Contents/Frameworks/Sparkle.framework" --sign "$CERT_NAME" --options runtime
codesign --force --options runtime --sign "$CERT_NAME" "$APP"
# The bundle sign must not change the helper (same identifier => same hash).
FINAL_CDHASH="$(codesign -dvvv "$APP/Contents/Resources/magsleep-helper" 2>&1 | sed -n 's/^CDHash=//p' | tr -d '[:space:]' || true)"
if [ "$FINAL_CDHASH" != "$HELPER_CDHASH" ]; then
    echo "error: helper cdhash changed after bundle signing (helper-cdhash.txt pins $HELPER_CDHASH, signed helper is ${FINAL_CDHASH:-unknown})" >&2
    exit 1
fi

# notarytool only accepts a zip (or dmg/pkg), not a bare .app bundle — package
# the app in a temp dir and submit that. stderr is kept visible so a rejected
# submission explains itself.
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/magsleep-notarize.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
ZIP="$TMP_DIR/MagSleep.zip"
echo "Packaging $APP for notarization…"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

echo "Submitting for notarization…"
if ! xcrun notarytool submit "$ZIP" --wait --keychain-profile "notarytool"; then
    echo "Notarization submission failed." >&2
    echo "Store your credentials first: xcrun notarytool store-credentials \"notarytool\"" >&2
    exit 1
fi

echo "Stapling…"
xcrun stapler staple "$APP"
echo "Notarized $APP"
