#!/bin/bash
# MagSleep doctor — read-only local support diagnostic (no sudo, no admin prompts).
#
# Usage: scripts/doctor.sh   (or `make doctor`)
#
# Reports, as one OK / WARN / FAIL line per check:
#   - dist/MagSleep.app presence, version, build-info.json, and codesign verification
#   - quarantine/provenance xattrs on the installed helper + LaunchDaemon plist and
#     on the built app bundle
#   - installed helper --status (config + identity) and bundled helper --status
#   - whether the installed helper matches the bundled one (content hash primary,
#     revision fallback) and the recorded revisions
#   - launchd job state for system/com.magsleep.helper
#   - /var/run/magsleep.sock existence, owner and mode
#   - /Library/Preferences/MagSleep/config.plist presence, readability and values
#
# Exit status: 0 when the diagnostic completed (warnings allowed); 1 when any
# check reported FAIL (a broken state or a required check could not run).
#
# This script only reads state. It never writes MagSleep config/cache files,
# touches the SMC, creates the socket, invokes sudo, or prompts for admin rights.
# Helpers that predate --status are detected read-only (symbol scan) and never
# executed: passing --status to an old helper would start the daemon instead.
set -uo pipefail

APP_INFO_VERSION=""
OK_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0

ok() {
    printf 'OK    %s\n' "$*"
    OK_COUNT=$((OK_COUNT + 1))
}

warn() {
    printf 'WARN  %s\n' "$*"
    WARN_COUNT=$((WARN_COUNT + 1))
}

fail() {
    printf 'FAIL  %s\n' "$*"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$ROOT" || exit 1

APP="$ROOT/dist/MagSleep.app"
INFO_PLIST="$APP/Contents/Info.plist"
BUILD_INFO="$APP/Contents/Resources/build-info.json"
BUNDLED_HELPER="$APP/Contents/Resources/magsleep-helper"
BUNDLED_REV_FILE="$APP/Contents/Resources/helper-revision.txt"

HELPER="/Library/PrivilegedHelperTools/com.magsleep.helper"
HELPER_PLIST="/Library/LaunchDaemons/com.magsleep.helper.plist"
HELPER_VERSION_FILE="/Library/Preferences/MagSleep/helper-version.txt"
CONFIG_FILE="/Library/Preferences/MagSleep/config.plist"
SOCKET_FILE="/var/run/magsleep.sock"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/magsleep-doctor.XXXXXX")" || {
    echo "FAIL  could not create a temporary directory for command output"
    exit 1
}
trap 'rm -rf "$TMP_DIR"' EXIT
RUN_INDEX=0

# Runs a command with a wall-clock bound, redirecting stdout+stderr to $2.
# Returns the command's status, or 124 on timeout.
run_bounded() {
    local timeout="$1"
    local outfile="$2"
    shift 2
    "$@" </dev/null >"$outfile" 2>&1 &
    local pid=$!
    local ticks=0
    local max=$((timeout * 10))
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$ticks" -ge "$max" ]; then
            kill -TERM "$pid" 2>/dev/null || true
            sleep 0.2
            kill -KILL "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
            return 124
        fi
        sleep 0.1
        ticks=$((ticks + 1))
    done
    wait "$pid"
}

# Extracts a flat JSON field from a helper --status object (single- or multi-line).
# Strings are returned unquoted; null/booleans/numbers are returned verbatim.
json_field() {
    local json="$1"
    local key="$2"
    printf '%s\n' "$json" | awk -v k="$key" '
        { buf = buf (NR > 1 ? " " : "") $0 }
        END {
            line = buf
            if (!match(line, "\"" k "\"[ \t]*:")) { exit }
            rest = substr(line, RSTART + RLENGTH)
            sub(/^[ \t]*/, "", rest)
            if (substr(rest, 1, 1) == "\"") {
                rest = substr(rest, 2)
                j = index(rest, "\"")
                if (j > 0) print substr(rest, 1, j - 1)
            } else {
                match(rest, /^(true|false|null|-?[0-9]+)/)
                if (RLENGTH > 0) print substr(rest, 1, RLENGTH)
            }
        }'
}

is_status_json() {
    local text="$1"
    case "$text" in *'"mode":'*) ;; *) return 1 ;; esac
    case "$text" in *'"enabled":'*) ;; *) return 1 ;; esac
    case "$text" in *'"nightScheduleEnabled":'*) ;; *) return 1 ;; esac
    case "$text" in *'"revision":'*) ;; *) return 1 ;; esac
    case "$text" in *'"contentHash":'*) ;; *) return 1 ;; esac
    return 0
}

# True when the helper binary contains the --status one-shot's symbol. There is
# no argument-probing alternative: an old helper treats any unknown argument as
# "start the daemon", so it must never be invoked to test support.
helper_supports_status() {
    local bin="$1"
    [ -f "$bin" ] && [ -x "$bin" ] || return 1
    local symbols=""
    if command -v nm >/dev/null 2>&1; then
        symbols="$(nm "$bin" 2>/dev/null || true)"
        case "$symbols" in
            *printStatus*) return 0 ;;
        esac
    fi
    if command -v strings >/dev/null 2>&1; then
        symbols="$(strings -a "$bin" 2>/dev/null || true)"
        case "$symbols" in
            *printStatus*) return 0 ;;
        esac
    fi
    # Last resort: the Swift symbol name is plain text in the binary.
    if command -v grep >/dev/null 2>&1; then
        if LC_ALL=C grep -a -q 'printStatus' "$bin" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

read_trimmed() {
    local file="$1"
    [ -r "$file" ] || return 0
    tr -d '[:space:]' <"$file" 2>/dev/null || true
}

nullable() {
    if [ -z "${1:-}" ]; then
        printf 'null'
    else
        printf '%s' "$1"
    fi
}

xattr_details() {
    printf '%s' "$1" | awk 'NF { printf "%s%s", sep, $0; sep = "; " }'
}

first_line() {
    printf '%s\n' "$1" | awk 'NF { print; exit }'
}

config_plist_value() {
    local key="$1"
    if command -v plutil >/dev/null 2>&1 && [ -r "$CONFIG_FILE" ]; then
        plutil -extract "$key" raw -o - "$CONFIG_FILE" 2>/dev/null || true
    fi
}

echo "MagSleep doctor — read-only diagnostic"
echo "Repository: $ROOT"
echo ""

# ---------------------------------------------------------------------------
# App bundle
# ---------------------------------------------------------------------------
APP_PRESENT=0
if [ -d "$APP" ]; then
    APP_PRESENT=1
    if [ ! -f "$INFO_PLIST" ]; then
        fail "app bundle dist/MagSleep.app exists but Contents/Info.plist is missing"
    elif ! command -v plutil >/dev/null 2>&1; then
        fail "cannot read dist/MagSleep.app Info.plist: plutil is unavailable"
    else
        APP_VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$INFO_PLIST" 2>/dev/null || true)"
        APP_BUILD="$(plutil -extract CFBundleVersion raw -o - "$INFO_PLIST" 2>/dev/null || true)"
        if [ -n "$APP_VERSION" ] && [ -n "$APP_BUILD" ]; then
            APP_INFO_VERSION="$APP_VERSION"
            ok "app bundle dist/MagSleep.app: version $APP_VERSION (build $APP_BUILD)"
        else
            fail "app bundle dist/MagSleep.app: Info.plist is missing CFBundleShortVersionString or CFBundleVersion"
        fi
    fi

    if [ -f "$BUILD_INFO" ]; then
        BUILD_INFO_TEXT="$(cat "$BUILD_INFO" 2>/dev/null || true)"
        BI_VERSION="$(json_field "$BUILD_INFO_TEXT" version)"
        BI_BUILD="$(json_field "$BUILD_INFO_TEXT" buildNumber)"
        BI_BUILDER="$(json_field "$BUILD_INFO_TEXT" builtBy)"
        BI_COMMIT="$(json_field "$BUILD_INFO_TEXT" commit)"
        if [ -n "$BI_VERSION" ] && [ -n "$BI_BUILDER" ]; then
            ok "build-info.json: version $(nullable "$BI_VERSION"), build $(nullable "$BI_BUILD"), builtBy $(nullable "$BI_BUILDER"), commit $(nullable "$BI_COMMIT")"
        else
            warn "build-info.json is present but could not be parsed (expected version/buildNumber/builtBy/commit)"
        fi
    else
        warn "build-info.json not found in dist/MagSleep.app (bundle may be from an older build)"
    fi

    if command -v codesign >/dev/null 2>&1; then
        CODESIGN_OUT="$TMP_DIR/codesign.$((RUN_INDEX++))"
        run_bounded 15 "$CODESIGN_OUT" codesign --verify --deep --strict "$APP"
        CODESIGN_RC=$?
        if [ "$CODESIGN_RC" -eq 0 ]; then
            ok "codesign --verify --deep --strict dist/MagSleep.app passed"
        else
            CODESIGN_DETAIL="$(first_line "$(cat "$CODESIGN_OUT" 2>/dev/null || true)")"
            if [ "$CODESIGN_RC" -eq 124 ]; then
                fail "codesign verification timed out"
            elif [ -n "$CODESIGN_DETAIL" ]; then
                fail "codesign verification failed: $CODESIGN_DETAIL"
            else
                fail "codesign verification failed (exit $CODESIGN_RC)"
            fi
        fi
    else
        fail "codesign is unavailable; cannot verify dist/MagSleep.app"
    fi

    if command -v xattr >/dev/null 2>&1; then
        XATTR_OUT="$TMP_DIR/xattr.app.$((RUN_INDEX++))"
        if ! xattr -lr "$APP" >"$XATTR_OUT" 2>/dev/null; then
            if [ ! -s "$XATTR_OUT" ]; then
                warn "could not read xattrs on dist/MagSleep.app"
            fi
        fi
        XATTR_QUARANTINE="$(grep -E 'com\.apple\.quarantine' "$XATTR_OUT" 2>/dev/null | head -n 5 || true)"
        XATTR_PROVENANCE="$(grep -E 'com\.apple\.provenance' "$XATTR_OUT" 2>/dev/null | head -n 5 || true)"
        if [ -n "$XATTR_QUARANTINE" ]; then
            warn "quarantine xattr on dist/MagSleep.app: $(xattr_details "$XATTR_QUARANTINE")"
        elif [ -n "$XATTR_PROVENANCE" ]; then
            ok "dist/MagSleep.app has only com.apple.provenance xattrs (normal for locally built bundles; install-helper strips it from the installed helper and LaunchDaemon plist)"
        else
            ok "no quarantine/provenance xattrs on dist/MagSleep.app"
        fi
    else
        warn "xattr is unavailable; could not check dist/MagSleep.app xattrs"
    fi
else
    warn "app bundle dist/MagSleep.app not found (run \`make app VERSION=x.y.z\` first)"
fi

# ---------------------------------------------------------------------------
# Installed helper
# ---------------------------------------------------------------------------
INSTALLED_STATUS_OK=0
INSTALLED_STATUS_CAPABLE=0
INSTALLED_REV=""
INSTALLED_HASH=""
INSTALLED_MODE=""
INSTALLED_ENABLED=""
INSTALLED_NIGHT=""
INSTALLED_REV_FILE="$(read_trimmed "$HELPER_VERSION_FILE")"

if [ ! -e "$HELPER" ]; then
    warn "installed helper not found: $HELPER (MagSleep helper has never been installed)"
else
    if [ ! -x "$HELPER" ]; then
        fail "installed helper is not executable: $HELPER"
    elif helper_supports_status "$HELPER"; then
        INSTALLED_STATUS_CAPABLE=1
        STATUS_OUT="$TMP_DIR/installed-status.$((RUN_INDEX++))"
        run_bounded 5 "$STATUS_OUT" "$HELPER" --status
        STATUS_RC=$?
        STATUS_TEXT="$(cat "$STATUS_OUT" 2>/dev/null || true)"
        if [ "$STATUS_RC" -eq 124 ]; then
            fail "installed helper --status timed out"
        elif [ "$STATUS_RC" -ne 0 ]; then
            fail "installed helper --status failed (exit $STATUS_RC): $(first_line "$STATUS_TEXT")"
        elif ! is_status_json "$STATUS_TEXT"; then
            fail "installed helper --status returned unexpected output: $(first_line "$STATUS_TEXT")"
        else
            INSTALLED_STATUS_OK=1
            INSTALLED_MODE="$(json_field "$STATUS_TEXT" mode)"
            INSTALLED_ENABLED="$(json_field "$STATUS_TEXT" enabled)"
            INSTALLED_NIGHT="$(json_field "$STATUS_TEXT" nightScheduleEnabled)"
            INSTALLED_REV="$(json_field "$STATUS_TEXT" revision)"
            INSTALLED_HASH="$(json_field "$STATUS_TEXT" contentHash)"
            [ "$INSTALLED_REV" = "null" ] && INSTALLED_REV=""
            [ "$INSTALLED_HASH" = "null" ] && INSTALLED_HASH=""
            ok "installed helper --status: mode $(nullable "$INSTALLED_MODE"), enabled $(nullable "$INSTALLED_ENABLED"), nightScheduleEnabled $(nullable "$INSTALLED_NIGHT"), revision $(nullable "$INSTALLED_REV"), contentHash $(nullable "$INSTALLED_HASH")"
        fi
    else
        warn "installed helper predates --status (older helper); cannot query it — update/reinstall the helper"
    fi

    if command -v xattr >/dev/null 2>&1; then
        XATTR_OUT="$TMP_DIR/xattr.helper.$((RUN_INDEX++))"
        if ! xattr -l "$HELPER" >"$XATTR_OUT" 2>/dev/null; then
            if [ ! -s "$XATTR_OUT" ]; then
                warn "could not read xattrs on installed helper"
            fi
        fi
        XATTR_MATCHES="$(grep -E 'com\.apple\.(quarantine|provenance)' "$XATTR_OUT" 2>/dev/null | head -n 5 || true)"
        if [ -n "$XATTR_MATCHES" ]; then
            fail "quarantine/provenance xattr on installed helper: $(xattr_details "$XATTR_MATCHES")"
        else
            ok "no quarantine/provenance xattrs on installed helper"
        fi
    fi
fi

if [ -e "$HELPER_PLIST" ]; then
    if command -v xattr >/dev/null 2>&1; then
        XATTR_OUT="$TMP_DIR/xattr.plist.$((RUN_INDEX++))"
        if ! xattr -l "$HELPER_PLIST" >"$XATTR_OUT" 2>/dev/null; then
            if [ ! -s "$XATTR_OUT" ]; then
                warn "could not read xattrs on installed LaunchDaemon plist"
            fi
        fi
        XATTR_MATCHES="$(grep -E 'com\.apple\.(quarantine|provenance)' "$XATTR_OUT" 2>/dev/null | head -n 5 || true)"
        if [ -n "$XATTR_MATCHES" ]; then
            fail "quarantine/provenance xattr on installed LaunchDaemon plist: $(xattr_details "$XATTR_MATCHES")"
        else
            ok "no quarantine/provenance xattrs on installed LaunchDaemon plist"
        fi
    fi
else
    warn "installed LaunchDaemon plist not found: $HELPER_PLIST"
fi

# ---------------------------------------------------------------------------
# Bundled helper
# ---------------------------------------------------------------------------
BUNDLED_STATUS_OK=0
BUNDLED_STATUS_CAPABLE=0
BUNDLED_REV=""
BUNDLED_HASH=""
BUNDLED_MODE=""
BUNDLED_ENABLED=""
BUNDLED_NIGHT=""
BUNDLED_REV="$(read_trimmed "$BUNDLED_REV_FILE")"

if [ ! -d "$APP" ]; then
    warn "bundled helper not checked: dist/MagSleep.app is absent"
elif [ ! -x "$BUNDLED_HELPER" ]; then
    warn "bundled helper not found or not executable: $BUNDLED_HELPER"
elif helper_supports_status "$BUNDLED_HELPER"; then
    BUNDLED_STATUS_CAPABLE=1
    STATUS_OUT="$TMP_DIR/bundled-status.$((RUN_INDEX++))"
    run_bounded 5 "$STATUS_OUT" "$BUNDLED_HELPER" --status
    STATUS_RC=$?
    STATUS_TEXT="$(cat "$STATUS_OUT" 2>/dev/null || true)"
    if [ "$STATUS_RC" -eq 124 ]; then
        fail "bundled helper --status timed out"
    elif [ "$STATUS_RC" -ne 0 ]; then
        fail "bundled helper --status failed (exit $STATUS_RC): $(first_line "$STATUS_TEXT")"
    elif ! is_status_json "$STATUS_TEXT"; then
        fail "bundled helper --status returned unexpected output: $(first_line "$STATUS_TEXT")"
    else
        BUNDLED_STATUS_OK=1
        BUNDLED_MODE="$(json_field "$STATUS_TEXT" mode)"
        BUNDLED_ENABLED="$(json_field "$STATUS_TEXT" enabled)"
        BUNDLED_NIGHT="$(json_field "$STATUS_TEXT" nightScheduleEnabled)"
        BUNDLED_HASH="$(json_field "$STATUS_TEXT" contentHash)"
        [ "$BUNDLED_HASH" = "null" ] && BUNDLED_HASH=""
        ok "bundled helper --status: mode $(nullable "$BUNDLED_MODE"), enabled $(nullable "$BUNDLED_ENABLED"), nightScheduleEnabled $(nullable "$BUNDLED_NIGHT"), contentHash $(nullable "$BUNDLED_HASH")"
    fi
else
    warn "bundled helper predates --status (stale dist build?) — rebuild with \`make app\`"
fi

# ---------------------------------------------------------------------------
# Installed vs bundled helper comparison (content hash primary, revision fallback)
# ---------------------------------------------------------------------------
if [ ! -e "$HELPER" ]; then
    warn "helper comparison not applicable: installed helper is missing"
elif [ ! -d "$APP" ]; then
    warn "helper comparison not applicable: dist/MagSleep.app is missing"
else
    CMP_INSTALLED_REV="${INSTALLED_REV_FILE:-$INSTALLED_REV}"
    CMP_BUNDLED_REV="$BUNDLED_REV"
    if [ "$INSTALLED_STATUS_CAPABLE" -ne "$BUNDLED_STATUS_CAPABLE" ]; then
        if [ "$BUNDLED_STATUS_CAPABLE" -eq 1 ]; then
            warn "installed helper is OUTDATED (installed helper predates --status; bundled helper supports it; installed revision $(nullable "$CMP_INSTALLED_REV"), bundled revision $(nullable "$CMP_BUNDLED_REV"))"
        else
            warn "cannot determine whether the installed helper is current (installed helper supports --status, bundled helper predates it; rebuild with \`make app\`)"
        fi
    elif [ "$INSTALLED_STATUS_CAPABLE" -eq 1 ] && { [ "$INSTALLED_STATUS_OK" -ne 1 ] || [ "$BUNDLED_STATUS_OK" -ne 1 ]; }; then
        warn "cannot determine whether the installed helper is current (helper --status comparison unavailable)"
    elif [ -n "$INSTALLED_HASH" ] && [ -n "$BUNDLED_HASH" ]; then
        if [ "$INSTALLED_HASH" = "$BUNDLED_HASH" ]; then
            ok "installed helper matches bundled helper (content hash match; installed revision $(nullable "$CMP_INSTALLED_REV"), bundled revision $(nullable "$CMP_BUNDLED_REV"))"
        else
            warn "installed helper is OUTDATED (content hash mismatch; installed revision $(nullable "$CMP_INSTALLED_REV"), bundled revision $(nullable "$CMP_BUNDLED_REV"))"
        fi
    elif [ -n "$CMP_INSTALLED_REV" ] && [ -n "$CMP_BUNDLED_REV" ]; then
        if [ "$CMP_INSTALLED_REV" = "$CMP_BUNDLED_REV" ]; then
            ok "installed helper matches bundled helper (revision fallback — content hash unavailable; revision $CMP_INSTALLED_REV)"
        else
            warn "installed helper is OUTDATED (revision fallback — content hash unavailable; installed revision $CMP_INSTALLED_REV, bundled revision $CMP_BUNDLED_REV)"
        fi
    else
        warn "cannot determine whether the installed helper is current (content hash and revision unavailable)"
    fi
fi

# ---------------------------------------------------------------------------
# launchd job
# ---------------------------------------------------------------------------
if command -v launchctl >/dev/null 2>&1; then
    LAUNCH_OUT="$TMP_DIR/launchctl.$((RUN_INDEX++))"
    run_bounded 5 "$LAUNCH_OUT" launchctl print system/com.magsleep.helper
    LAUNCH_RC=$?
    LAUNCH_TEXT="$(cat "$LAUNCH_OUT" 2>/dev/null || true)"
    if [ "$LAUNCH_RC" -eq 0 ]; then
        LAUNCH_STATE="$(printf '%s\n' "$LAUNCH_TEXT" | awk -F' = ' '/^[[:space:]]*state = / { print $2; exit }')"
        LAUNCH_PID="$(printf '%s\n' "$LAUNCH_TEXT" | awk -F' = ' '/^[[:space:]]*pid = / { print $2; exit }')"
        if [ "$LAUNCH_STATE" = "running" ]; then
            if [ -n "$LAUNCH_PID" ]; then
                ok "launchd job system/com.magsleep.helper: running (pid $LAUNCH_PID)"
            else
                ok "launchd job system/com.magsleep.helper: running"
            fi
        else
            warn "launchd job system/com.magsleep.helper: loaded but state=${LAUNCH_STATE:-unknown} (not running)"
        fi
    elif [ "$LAUNCH_RC" -eq 124 ]; then
        warn "launchctl print system/com.magsleep.helper timed out"
    else
        DETAIL="$(first_line "$LAUNCH_TEXT")"
        if [ -n "$DETAIL" ]; then
            warn "launchd job system/com.magsleep.helper: not loaded ($DETAIL)"
        else
            warn "launchd job system/com.magsleep.helper: not loaded"
        fi
    fi
else
    fail "launchctl is unavailable; cannot inspect the helper job"
fi

# ---------------------------------------------------------------------------
# Socket
# ---------------------------------------------------------------------------
if command -v stat >/dev/null 2>&1; then
    if [ -e "$SOCKET_FILE" ]; then
        SOCKET_MODE="$(stat -f '%Lp' "$SOCKET_FILE" 2>/dev/null || true)"
        SOCKET_OWNER="$(stat -f '%Su:%Sg' "$SOCKET_FILE" 2>/dev/null || true)"
        if [ ! -S "$SOCKET_FILE" ]; then
            fail "$SOCKET_FILE exists but is not a socket (mode ${SOCKET_MODE:-?}, owner ${SOCKET_OWNER:-?})"
        else
            SOCKET_PROBLEMS=""
            [ "$SOCKET_MODE" = "666" ] || SOCKET_PROBLEMS="mode $SOCKET_MODE (expected 666)"
            case "$SOCKET_OWNER" in
                root:*) ;;
                *) SOCKET_PROBLEMS="${SOCKET_PROBLEMS:+$SOCKET_PROBLEMS; }owner $SOCKET_OWNER (expected root)" ;;
            esac
            if [ -z "$SOCKET_PROBLEMS" ]; then
                ok "socket $SOCKET_FILE: mode $SOCKET_MODE, owner $SOCKET_OWNER"
            else
                warn "socket $SOCKET_FILE: mode ${SOCKET_MODE:-?}, owner ${SOCKET_OWNER:-?} — $SOCKET_PROBLEMS"
            fi
        fi
    else
        warn "socket $SOCKET_FILE not found (helper may not be running or installed)"
    fi
else
    fail "stat is unavailable; cannot inspect $SOCKET_FILE"
fi

# ---------------------------------------------------------------------------
# Config file
# ---------------------------------------------------------------------------
if [ ! -e "$CONFIG_FILE" ]; then
    warn "config file not found: $CONFIG_FILE"
elif [ ! -r "$CONFIG_FILE" ]; then
    CONFIG_PERMS="$(stat -f '%Su:%Sg %Lp' "$CONFIG_FILE" 2>/dev/null || true)"
    warn "config file is not readable: $CONFIG_FILE${CONFIG_PERMS:+ ($CONFIG_PERMS)}"
else
    CONFIG_PERMS="$(stat -f '%Su:%Sg %Lp' "$CONFIG_FILE" 2>/dev/null || true)"
    if [ "$INSTALLED_STATUS_OK" -eq 1 ]; then
        CONFIG_VALUES="mode $INSTALLED_MODE, enabled $INSTALLED_ENABLED, nightScheduleEnabled $INSTALLED_NIGHT (from installed --status)"
    else
        CFG_MODE="$(config_plist_value mode)"
        CFG_ENABLED="$(config_plist_value enabled)"
        CFG_NIGHT="$(config_plist_value nightScheduleEnabled)"
        [ -n "$CFG_NIGHT" ] || CFG_NIGHT="false"
        CONFIG_VALUES="mode ${CFG_MODE:-?}, enabled ${CFG_ENABLED:-?}, nightScheduleEnabled $CFG_NIGHT (from plist; --status unavailable)"
    fi
    ok "config $CONFIG_FILE readable${CONFIG_PERMS:+ ($CONFIG_PERMS)}: $CONFIG_VALUES"
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
echo "Summary: $OK_COUNT ok, $WARN_COUNT warning(s), $FAIL_COUNT failure(s)"
if [ "$FAIL_COUNT" -gt 0 ]; then
    exit 1
fi
exit 0
