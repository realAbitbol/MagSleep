#!/bin/bash
# Removes the MagSleep privileged helper and hands the LED back to macOS.
# Runs as root. Usage: uninstall-helper.sh
set -euo pipefail

export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
unset BASH_ENV ENV CDPATH TMPDIR MAGSLEEP_INSTALL_LOCKED

LOCKED=0
if [ "${1:-}" = "--locked" ]; then
    LOCKED=1
    shift
fi

LABEL="com.magsleep.helper"
BIN="/Library/PrivilegedHelperTools/$LABEL"
PLIST="/Library/LaunchDaemons/$LABEL.plist"
LOG_DIR="/Library/Logs/MagSleep"
CONFIG_DIR="/Library/Preferences/MagSleep"
LOCK_DIR="/var/run/magsleep-install.lock"
LOCK_ACQUIRED=0

if [ "$(/usr/bin/id -u)" -ne 0 ]; then
    echo "refusing to uninstall: must run as root" >&2
    exit 1
fi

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

if [ "$LOCKED" -eq 0 ]; then
    if ! acquire_lock; then
        echo "Another MagSleep install/uninstall is already in progress." >&2
        exit 75
    fi
    LOCK_ACQUIRED=1
    trap release_lock EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    rc=0
    /bin/bash "$0" --locked "$@" || rc=$?
    release_lock
    exit "$rc"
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

/bin/launchctl bootout "system/$LABEL" 2>/dev/null || true
if ! wait_for_job_gone; then
    echo "could not unload system/$LABEL; refusing to remove its files while it is still loaded" >&2
    exit 1
fi

if [ -x "$BIN" ]; then
    if "$BIN" --reset; then
        :
    else
        /bin/sleep 0.2
        if "$BIN" --reset; then
            :
        else
            echo "refusing to uninstall: failed to restore the MagSafe LED to macOS control" >&2
            exit 1
        fi
    fi
fi

/bin/rm -f "$BIN" "$PLIST"
/bin/rm -f /var/run/magsleep.sock
/bin/rm -rf "$LOG_DIR"
/bin/rm -rf "$CONFIG_DIR"
/bin/rm -rf /tmp/magsleep
echo "MagSleep helper removed"
