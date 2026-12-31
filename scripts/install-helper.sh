#!/bin/bash
# Installs the MagSleep privileged helper. Runs as root, invoked by the app.
# Usage: install-helper.sh <app-resources-dir> [helper-revision]
#
# Security model: this script is invoked through `osascript ... with
# administrator privileges` with a clean environment. All privileged work is
# done from files copied into a root-owned staging directory, verified before
# the old helper is disturbed, and rolled back if launchd rejects the new job.
set -euo pipefail
umask 077

export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
unset BASH_ENV ENV CDPATH TMPDIR MAGSLEEP_INSTALL_LOCKED

LOCKED=0
if [ "${1:-}" = "--locked" ]; then
    LOCKED=1
    shift
fi

RESOURCES="${1:-}"
LABEL="com.magsleep.helper"
BIN="/Library/PrivilegedHelperTools/$LABEL"
PLIST="/Library/LaunchDaemons/$LABEL.plist"
LOG_DIR="/Library/Logs/MagSleep"
CONFIG_DIR="/Library/Preferences/MagSleep"
HELPER_REVISION="${2:-unknown}"
LOCK_DIR="/var/run/magsleep-install.lock"
LOCK_ACQUIRED=0
STAGE_DIR=""
BIN_NEW="$BIN.new"
PLIST_NEW="$PLIST.new"
ROLLBACK_NEEDED=0

if [ "$(/usr/bin/id -u)" -ne 0 ]; then
    echo "refusing to install: must run as root" >&2
    exit 1
fi
if [ -z "$RESOURCES" ]; then
    echo "refusing to install: missing app resources directory" >&2
    exit 1
fi
case "$RESOURCES" in
    /*) ;;
    *) echo "refusing to install: resources path must be absolute" >&2; exit 1 ;;
esac

lock_is_stale() {
    local pid_file="$LOCK_DIR/pid"
    [ -f "$pid_file" ] || return 1
    local pid
    pid="$(/bin/cat "$pid_file" 2>/dev/null || true)"
    case "$pid" in
        ''|*[!0-9]*) return 1 ;;
    esac
    ! /bin/kill -0 "$pid" 2>/dev/null
}

acquire_lock() {
    if [ -f "$LOCK_DIR" ] && [ ! -d "$LOCK_DIR" ]; then
        /bin/rm -f "$LOCK_DIR"
    fi
    if /bin/mkdir "$LOCK_DIR" 2>/dev/null; then
        /bin/echo "$$" > "$LOCK_DIR/pid" 2>/dev/null || true
        return 0
    fi
    if lock_is_stale; then
        /bin/rm -rf "$LOCK_DIR"
        if /bin/mkdir "$LOCK_DIR" 2>/dev/null; then
            /bin/echo "$$" > "$LOCK_DIR/pid" 2>/dev/null || true
            return 0
        fi
    fi
    return 1
}

release_lock() {
    if [ "$LOCK_ACQUIRED" -eq 1 ]; then
        LOCK_ACQUIRED=0
        /bin/rm -rf "$LOCK_DIR"
    fi
}

cleanup() {
    local rc=$?
    trap - EXIT
    if [ "$ROLLBACK_NEEDED" -eq 1 ]; then
        ROLLBACK_NEEDED=0
        set +e
        restore_previous || true
    fi
    /bin/rm -f "$BIN_NEW" "$PLIST_NEW"
    if [ -n "$STAGE_DIR" ] && [ -d "$STAGE_DIR" ]; then
        /bin/rm -rf "$STAGE_DIR"
    fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

if [ "$LOCKED" -eq 0 ]; then
    if ! acquire_lock; then
        echo "Another MagSleep install is already in progress." >&2
        exit 75
    fi
    LOCK_ACQUIRED=1
    trap release_lock EXIT
    rc=0
    /bin/bash "$0" --locked "$RESOURCES" "$HELPER_REVISION" || rc=$?
    release_lock
    exit "$rc"
fi

# Integrity check of the source bundle before any privileged write. These
# checks intentionally run before the old helper is touched; the verified
# copies are then staged under a root-only directory.
BUNDLE="$(/usr/bin/dirname "$(/usr/bin/dirname "$RESOURCES")")"
if ! /usr/bin/codesign --verify --deep --strict "$BUNDLE" 2>/dev/null; then
    echo "refusing to install: the MagSleep app bundle failed signature validation (tampered app?)" >&2
    exit 1
fi
if [ ! -s "$RESOURCES/helper-cdhash.txt" ]; then
    echo "refusing to install: missing or empty helper-cdhash.txt in the bundle (fail-closed cdhash pin)" >&2
    exit 1
fi
EXPECTED_CDHASH="$(/usr/bin/tr -d '[:space:]' < "$RESOURCES/helper-cdhash.txt")"
if ! [[ "$EXPECTED_CDHASH" =~ ^[0-9a-fA-F]{40,64}$ ]]; then
    echo "refusing to install: malformed helper-cdhash.txt in the bundle (fail-closed cdhash pin)" >&2
    exit 1
fi
if [ ! -s "$RESOURCES/helper-plist-sha256.txt" ]; then
    echo "refusing to install: missing or empty helper-plist-sha256.txt in the bundle (fail-closed plist pin)" >&2
    exit 1
fi
EXPECTED_PLIST_SHA="$(/usr/bin/tr -d '[:space:]' < "$RESOURCES/helper-plist-sha256.txt")"
if ! [[ "$EXPECTED_PLIST_SHA" =~ ^[0-9a-f]{64}$ ]]; then
    echo "refusing to install: malformed helper-plist-sha256.txt in the bundle (fail-closed plist pin)" >&2
    exit 1
fi
if [ ! -f "$RESOURCES/magsleep-helper" ] || [ ! -f "$RESOURCES/$LABEL.plist" ]; then
    echo "refusing to install: bundled helper binary or LaunchDaemon plist is missing" >&2
    exit 1
fi

# Directory creation and staging happen only after the bundle and pins pass
# validation. The lock directory under /var/run is the sole pre-verification write.
/usr/bin/install -d -m 755 -o root -g wheel /Library/PrivilegedHelperTools "$LOG_DIR" "$CONFIG_DIR"
STAGE_DIR="$(/usr/bin/mktemp -d /Library/PrivilegedHelperTools/.magsleep-stage.XXXXXX)"
/usr/sbin/chown -R root:wheel "$STAGE_DIR"
/bin/chmod 700 "$STAGE_DIR"
BACKUP_DIR="$STAGE_DIR/backup"
/usr/bin/install -d -m 700 -o root -g wheel "$BACKUP_DIR"

# Copy source files once into root-owned staging. Every subsequent check and
# installation uses only these staged copies (no TOCTOU with the bundle).
/usr/bin/install -m 755 -o root -g wheel "$RESOURCES/magsleep-helper" "$STAGE_DIR/magsleep-helper"
/usr/bin/install -m 644 -o root -g wheel "$RESOURCES/$LABEL.plist" "$STAGE_DIR/$LABEL.plist"

STAGED_CDHASH="$(/usr/bin/codesign -dvvv "$STAGE_DIR/magsleep-helper" 2>&1 | /usr/bin/sed -n 's/^CDHash=//p' | /usr/bin/tr -d '[:space:]' || true)"
if [ -z "$STAGED_CDHASH" ] || [ "$STAGED_CDHASH" != "$EXPECTED_CDHASH" ]; then
    echo "refusing to install: staged helper binary does not match the app's recorded cdhash (tampered bundle?)" >&2
    exit 1
fi
STAGED_PLIST_SHA="$(/usr/bin/shasum -a 256 "$STAGE_DIR/$LABEL.plist" | /usr/bin/awk '{print $1}')"
if [ "$STAGED_PLIST_SHA" != "$EXPECTED_PLIST_SHA" ]; then
    echo "refusing to install: staged LaunchDaemon plist does not match the app's recorded hash" >&2
    exit 1
fi
if ! /usr/bin/plutil -lint "$STAGE_DIR/$LABEL.plist" >/dev/null; then
    echo "refusing to install: bundled LaunchDaemon plist is invalid" >&2
    exit 1
fi

# Launchd is stricter than a plain codesign check and rejects binaries signed
# at another path. Prepare and validate the final binary while still staged,
# then install it from the staging directory.
/usr/bin/xattr -dr com.apple.quarantine "$STAGE_DIR/magsleep-helper" "$STAGE_DIR/$LABEL.plist" 2>/dev/null || true
/usr/bin/xattr -dr com.apple.provenance "$STAGE_DIR/magsleep-helper" "$STAGE_DIR/$LABEL.plist" 2>/dev/null || true
/usr/bin/codesign --force --sign - -i "$LABEL" "$STAGE_DIR/magsleep-helper" || {
    echo "could not sign staged helper binary" >&2
    exit 1
}
if ! /usr/bin/codesign -v "$STAGE_DIR/magsleep-helper"; then
    echo "staged helper binary failed signature validation" >&2
    exit 1
fi
/bin/chmod 755 "$STAGE_DIR/magsleep-helper"
/bin/chmod 644 "$STAGE_DIR/$LABEL.plist"

# Preserve the previous install for rollback. These copies never touch the
# live helper until the new staged files have passed every check above.
BACKUP_BIN="$BACKUP_DIR/old-helper"
BACKUP_PLIST="$BACKUP_DIR/old.plist"
BACKUP_VERSION="$BACKUP_DIR/old-version"
if [ -f "$BIN" ]; then
    /bin/cp -p "$BIN" "$BACKUP_BIN"
fi
if [ -f "$PLIST" ]; then
    /bin/cp -p "$PLIST" "$BACKUP_PLIST"
fi
if [ -f "$CONFIG_DIR/helper-version.txt" ]; then
    /bin/cp -p "$CONFIG_DIR/helper-version.txt" "$BACKUP_VERSION"
fi

wait_for_job_gone() {
    for ((i = 0; i < 30; i++)); do
        if ! /bin/launchctl print "system/$LABEL" >/dev/null 2>&1; then
            return 0
        fi
        /bin/sleep 0.5
    done
    return 1
}

restore_previous() {
    /bin/rm -f "$BIN" "$PLIST"
    if [ -f "$BACKUP_BIN" ]; then
        /usr/bin/install -m 755 -o root -g wheel "$BACKUP_BIN" "$BIN"
    fi
    if [ -f "$BACKUP_PLIST" ]; then
        /usr/bin/install -m 644 -o root -g wheel "$BACKUP_PLIST" "$PLIST"
    fi
    if [ -f "$BACKUP_VERSION" ]; then
        /usr/bin/install -m 644 -o root -g wheel "$BACKUP_VERSION" "$CONFIG_DIR/helper-version.txt"
    else
        /bin/rm -f "$CONFIG_DIR/helper-version.txt"
    fi
    if [ -f "$PLIST" ]; then
        /bin/launchctl bootout "system/$LABEL" 2>/dev/null || true
        wait_for_job_gone || true
        /bin/launchctl bootstrap system "$PLIST" 2>/dev/null || true
    fi
}

/bin/launchctl bootout "system/$LABEL" 2>/dev/null || true
/bin/launchctl enable "system/$LABEL" 2>/dev/null || true
if ! wait_for_job_gone; then
    echo "could not unload the existing MagSleep helper; refusing to overwrite it" >&2
    exit 1
fi
ROLLBACK_NEEDED=1

/usr/bin/install -m 755 -o root -g wheel "$STAGE_DIR/magsleep-helper" "$BIN_NEW"
/usr/bin/install -m 644 -o root -g wheel "$STAGE_DIR/$LABEL.plist" "$PLIST_NEW"
/bin/mv -f "$BIN_NEW" "$BIN"
/bin/mv -f "$PLIST_NEW" "$PLIST"
/usr/bin/xattr -dr com.apple.quarantine "$BIN" "$PLIST" 2>/dev/null || true
/usr/bin/xattr -dr com.apple.provenance "$BIN" "$PLIST" 2>/dev/null || true

if [ ! -x "$BIN" ]; then
    echo "installed helper binary is not executable" >&2
    exit 1
fi
if ! /usr/bin/plutil -lint "$PLIST" >/dev/null; then
    echo "installed helper plist is invalid" >&2
    exit 1
fi
# launchd validates a daemon signature made at its final path; re-sign here
# after all staged verification has passed, then verify before bootstrap.
if ! /usr/bin/codesign --force --sign - -i "$LABEL" "$BIN"; then
    echo "could not sign installed helper binary at its final path" >&2
    exit 1
fi
if ! /usr/bin/codesign -v "$BIN"; then
    echo "installed helper binary failed signature validation" >&2
    exit 1
fi

BOOTSTRAP_RC=0
for attempt in 1 2 3; do
    BOOTSTRAP_RC=0
    /bin/launchctl bootstrap system "$PLIST" 2>"$STAGE_DIR/bootstrap.err" || BOOTSTRAP_RC=$?
    if [ "$BOOTSTRAP_RC" -eq 0 ]; then
        printf '%s\n' "$HELPER_REVISION" > "$CONFIG_DIR/helper-version.txt"
        /usr/sbin/chown root:wheel "$CONFIG_DIR/helper-version.txt"
        /bin/chmod 644 "$CONFIG_DIR/helper-version.txt"
        ROLLBACK_NEEDED=0
        echo "MagSleep helper installed"
        exit 0
    fi
    BOOTSTRAP_ERR="$(/bin/cat "$STAGE_DIR/bootstrap.err" 2>/dev/null || true)"
    echo "bootstrap attempt $attempt failed (exit $BOOTSTRAP_RC): $BOOTSTRAP_ERR" >&2
    /bin/sleep 2
    /bin/launchctl bootout "system/$LABEL" 2>/dev/null || true
    wait_for_job_gone || echo "warning: job still loaded after 15s; retrying anyway" >&2
done

echo "MagSleep helper bootstrap failed; restoring previous helper" >&2
exit 1
