#!/bin/bash
# Fetches the pinned Sparkle release into .build/sparkle/.
# Idempotent: reuses the cached copy when the version stamp matches.
set -euo pipefail

SPARKLE_VERSION="2.10.0"
SPARKLE_SHA256="c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c"
SPARKLE_URL="https://github.com/sparkle-project/Sparkle/releases/download/${SPARKLE_VERSION}/Sparkle-${SPARKLE_VERSION}.tar.xz"

cd "$(dirname "$0")/.."
CACHE=".build/sparkle"
STAMP="$CACHE/.version"
STAMP_VALUE="$SPARKLE_VERSION $SPARKLE_SHA256"
sha256_file() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        shasum -a 256 "$1" | awk '{print $1}'
    fi
}
cache_is_valid() {
    [ -f "$STAMP" ] && [ "$(cat "$STAMP" 2>/dev/null || true)" = "$STAMP_VALUE" ] \
        && [ -d "$CACHE/Sparkle.framework" ] && [ -x "$CACHE/bin/generate_appcast" ] || return 1
    if [ -x /usr/bin/codesign ]; then
        /usr/bin/codesign --verify --deep --strict "$CACHE/Sparkle.framework" >/dev/null 2>&1 || return 1
    fi
    return 0
}
if cache_is_valid; then
    echo "sparkle $SPARKLE_VERSION cached in $CACHE"
    exit 0
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/magsleep-sparkle.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
archive="$tmp/Sparkle-${SPARKLE_VERSION}.tar.xz"

echo "fetching Sparkle $SPARKLE_VERSION"
curl -fsSL --retry 5 --retry-delay 2 "$SPARKLE_URL" -o "$archive"
actual="$(sha256_file "$archive")"
if [ "$actual" != "$SPARKLE_SHA256" ]; then
    echo "error: Sparkle archive checksum mismatch (got $actual, expected $SPARKLE_SHA256)" >&2
    exit 1
fi

mkdir -p "$tmp/extract"
tar -xJf "$archive" -C "$tmp/extract" Sparkle.framework bin/generate_appcast
if [ ! -d "$tmp/extract/Sparkle.framework" ] || [ ! -x "$tmp/extract/bin/generate_appcast" ]; then
    echo "error: Sparkle archive did not contain Sparkle.framework and bin/generate_appcast" >&2
    exit 1
fi
rm -rf "$CACHE"
mkdir -p "$CACHE/bin"
cp -R "$tmp/extract/Sparkle.framework" "$CACHE/Sparkle.framework"
cp "$tmp/extract/bin/generate_appcast" "$CACHE/bin/generate_appcast"
chmod +x "$CACHE/bin/generate_appcast"
printf '%s' "$STAMP_VALUE" > "$STAMP"
echo "sparkle $SPARKLE_VERSION installed in $CACHE"
