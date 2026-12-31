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
RESOURCES="${1:-}"
USER_NAME="${2:-}"
RESOURCES="${RESOURCES%/}"
APP_BUNDLE=""
USER_HOME=""
USER_UID=""

case "$RESOURCES" in
    */Contents/Resources)
        APP_BUNDLE="$(/usr/bin/dirname "$(/usr/bin/dirname "$RESOURCES")")"
        ;;
esac
case "$APP_BUNDLE" in
    /*.app) ;;
    *) APP_BUNDLE="" ;;
esac

case "$USER_NAME" in
    ""|*[!A-Za-z0-9._-]*) USER_NAME="" ;;
esac
if [ -n "$USER_NAME" ]; then
    USER_UID="$(/usr/bin/id -u "$USER_NAME" 2>/dev/null || true)"
    case "$USER_UID" in
        ""|*[!0-9]*) USER_UID="" ;;
    esac
    USER_HOME="$(/usr/bin/dscl . -read "/Users/$USER_NAME" NFSHomeDirectory 2>/dev/null | /usr/bin/awk '{print $2}' || true)"
    case "$USER_HOME" in
        /Users/*) ;;
        *) USER_HOME="/Users/$USER_NAME" ;;
    esac
fi

if [ "$(/usr/bin/id -u)" -ne 0 ]; then
    echo "refusing to uninstall: must run as root" >&2
    exit 1
fi

if [ "$LOCKED" -eq 0 ]; then
    rc=0
    /usr/bin/lockf -s -t 0 -k "$LOCK_FILE" /bin/bash "$0" --locked "$@" || rc=$?
    if [ "$rc" -eq 0 ]; then
        /bin/rm -f "$LOCK_FILE"
    fi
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

# The app is still running while this script returns, and AppKit/Sparkle flush
# preferences during termination. Clean the user files only after the app has
# exited, then remove the app bundle too.
if [ -n "$USER_HOME" ]; then
    APP_PID=""
    if [ -n "$APP_BUNDLE" ]; then
        APP_PID="$(/usr/bin/pgrep -f "$APP_BUNDLE/Contents/MacOS/MagSleep" 2>/dev/null | /usr/bin/head -n 1 || true)"
    fi
    /usr/bin/nohup /bin/sh -c '
        pid="$1"
        home="$2"
        user="$3"
        bundle="$4"
        if [ -n "$pid" ]; then
            i=0
            while /bin/kill -0 "$pid" 2>/dev/null && [ "$i" -lt 100 ]; do
                /bin/sleep 0.1
                i=$((i + 1))
            done
        else
            /bin/sleep 0.5
        fi
        if [ -n "$user" ]; then
            /usr/bin/sudo -u "$user" -H /usr/bin/defaults delete com.magsleep.MagSleep >/dev/null 2>&1 || true
        fi
        /bin/rm -f "$home/Library/Preferences/com.magsleep.MagSleep.plist"
        /bin/rm -rf "$home/Library/Logs/MagSleep" \
            "$home/Library/Caches/com.magsleep.MagSleep" \
            "$home/Library/HTTPStorages/com.magsleep.MagSleep" \
            "$home/Library/Saved Application State/com.magsleep.MagSleep.savedState" \
            "$home/Library/Application Support/MagSleep"
        if [ -n "$bundle" ]; then
            /bin/rm -rf "$bundle"
        fi
    ' /bin/sh "$APP_PID" "$USER_HOME" "$USER_NAME" "$APP_BUNDLE" </dev/null >/dev/null 2>&1 &
fi
echo "MagSleep helper removed"
