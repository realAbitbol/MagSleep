#!/bin/bash
# Removes the MagSleep privileged helper and hands the LED back to macOS.
# Runs as root. Usage: uninstall-helper.sh [resources] [user]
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
LOCK_FILE="/var/run/magsleep-install.lock"

if [ "$(/usr/bin/id -u)" -ne 0 ]; then
    echo "refusing to uninstall: must run as root" >&2
    exit 1
fi

if [ "$LOCKED" -eq 0 ]; then
    rc=0
    /usr/bin/lockf -s -t 0 -k "$LOCK_FILE" /bin/bash "$0" --locked "$@" || rc=$?
    if [ "$rc" -eq 75 ]; then
        echo "Another MagSleep install/uninstall is already in progress." >&2
    fi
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
