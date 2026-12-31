#!/bin/bash
# Signs the Sparkle appcast for a new release entry. Shared by the CI release
# workflow's fresh-sign step and its feed-repair path, so the signing logic
# and its guards live in one place.
#
# Usage: sign-appcast.sh VERSION STAGEDIR
#   STAGEDIR must contain the update archive (MagSleep-$VERSION.zip), a seed
#   appcast.xml (if present), and MagSleep-$VERSION.md release notes. The
#   signed appcast.xml is written back into STAGEDIR.
# Env: SPARKLE_EDDSA_KEY — the 44-char base64 EdDSA private key, piped to
#   generate_appcast --ed-key-file - so it never lands on disk or in argv.
#
# Guards: the enclosure URL must point at the release asset, and the NEW entry
# must carry an EdDSA signature — a SPARKLE_EDDSA_KEY / SUPublicEDKey mismatch
# otherwise makes generate_appcast skip signing silently, and every Sparkle
# client would reject the update.
set -euo pipefail

VERSION="${1:?usage: sign-appcast.sh VERSION STAGEDIR}"
STAGE="${2:?}"
TAG="v$VERSION"
ASSET_URL="https://github.com/realAbitbol/MagSleep/releases/download/$TAG/MagSleep-$VERSION.zip"

# The appcast is signed with the SPARKLE_EDDSA_KEY secret. If that key is
# missing/empty, or doesn't derive the public key embedded in the app
# (packaging/Info.plist → SUPublicEDKey), every Sparkle client would silently
# reject the signed update. Fail closed before signing/publishing; there is no
# unauthenticated local bypass.
if [ -z "${SPARKLE_EDDSA_KEY:-}" ]; then
    echo "error: SPARKLE_EDDSA_KEY is not set; refusing to sign the appcast" >&2
    exit 1
fi
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd -P)"
export PATH="$HOME/.blood/bin:$PATH"
if [ "$(uname -m)" = "arm64" ] && command -v blood >/dev/null 2>&1; then
    mkdir -p "$ROOT_DIR/.build/tools"
    ( cd "$ROOT_DIR" && env -u SPARKLE_EDDSA_KEY blood build magsleep.verify_key.main --target macos-arm64 --release --opt=z --lto=full -o .build/tools/verify-sparkle-key ) || exit 1
    "$ROOT_DIR/.build/tools/verify-sparkle-key" "$ROOT_DIR/packaging/Info.plist" || {
        echo "error: SPARKLE_EDDSA_KEY does not match the app's SUPublicEDKey" >&2
        exit 1
    }
else
    python3 "$ROOT_DIR/scripts/verify-sparkle-key.py" "$ROOT_DIR/packaging/Info.plist" || {
        echo "error: SPARKLE_EDDSA_KEY does not match the app's SUPublicEDKey" >&2
        exit 1
    }
fi

# Locate generate_appcast: the fetched Sparkle tool, then PATH.
GENERATE_APPCAST="${GENERATE_APPCAST:-}"
if [ -z "$GENERATE_APPCAST" ] || [ ! -x "$GENERATE_APPCAST" ]; then
    GENERATE_APPCAST="$ROOT_DIR/.build/sparkle/bin/generate_appcast"
fi
if [ ! -x "$GENERATE_APPCAST" ]; then
    GENERATE_APPCAST="$(command -v generate_appcast || true)"
fi
if [ -z "$GENERATE_APPCAST" ] || [ ! -x "$GENERATE_APPCAST" ]; then
    echo "error: generate_appcast not found (build once so the Sparkle artifact exists)" >&2
    exit 1
fi

(
    cd "$STAGE"
    printf '%s\n' "${SPARKLE_EDDSA_KEY:-}" | "$GENERATE_APPCAST" --ed-key-file - --embed-release-notes .
)

# Point the enclosure at the release asset (generate_appcast writes a relative
# URL) and guard the rewrite so a format change can't silently 404 the feed.
# Rewrite via a temp file so GNU and BSD sed both work (no `sed -i ''`).
TMP_APPCAST="$(mktemp "$STAGE/appcast.xml.XXXXXX")"
trap 'rm -f "$TMP_APPCAST"' EXIT
VERSION_ESCAPED="$(printf '%s' "$VERSION" | sed 's/[.]/\\./g')"
if ! sed -E "s|url=\"[^\"]*MagSleep-$VERSION_ESCAPED\.zip\"|url=\"$ASSET_URL\"|" \
        "$STAGE/appcast.xml" > "$TMP_APPCAST"; then
    rm -f "$TMP_APPCAST"
    echo "error: enclosure URL rewrite failed for $TAG" >&2
    exit 1
fi
chmod 0644 "$TMP_APPCAST"
mv "$TMP_APPCAST" "$STAGE/appcast.xml"
if ! grep -Fq "releases/download/$TAG/" "$STAGE/appcast.xml"; then
    echo "error: enclosure URL rewrite failed for $TAG" >&2
    exit 1
fi
# The NEW entry must be EdDSA-signed. (The seed's older entries are already
# signed, so check the new item specifically, not just any signature.)
python3 - "$STAGE/appcast.xml" "$ASSET_URL" <<'PY'
import sys
import xml.etree.ElementTree as ET

path, asset_url = sys.argv[1], sys.argv[2]
sparkle = "http://www.andymatuschak.org/xml-namespaces/sparkle"
root = ET.parse(path).getroot()
for item in root.findall(".//item"):
    enclosure = item.find("enclosure")
    if enclosure is not None and enclosure.get("url") == asset_url:
        if enclosure.get(f"{{{sparkle}}}edSignature"):
            sys.exit(0)
        break
print(f"error: no EdDSA signature on the new appcast entry for {asset_url}", file=sys.stderr)
sys.exit(1)
PY

echo "signed appcast entry for $TAG"
