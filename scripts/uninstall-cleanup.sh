#!/bin/bash
# Removes MagSleep user data and app bundle after the app exits.
# Runs as the logged-in user, not root. Usage: uninstall-cleanup.sh <pid> <home> <bundle>
set -u

export PATH="/usr/bin:/bin:/usr/sbin:/sbin"

PID="${1:-}"
HOME_DIR="${2:-${HOME:-}}"
APP_BUNDLE="${3:-}"

case "$PID" in
    ''|*[!0-9]*) PID="" ;;
esac
case "$HOME_DIR" in
    /|/..|*..*) HOME_DIR="" ;;
    /*) ;;
    *) HOME_DIR="" ;;
esac
case "$APP_BUNDLE" in
    /*.app) ;;
    *) APP_BUNDLE="" ;;
esac

if [ -n "$PID" ]; then
    i=0
    while /bin/kill -0 "$PID" 2>/dev/null && [ "$i" -lt 100 ]; do
        /bin/sleep 0.1
        i=$((i + 1))
    done
else
    /bin/sleep 0.5
fi

/usr/bin/defaults delete com.magsleep.MagSleep >/dev/null 2>&1 || true

if [ -n "$HOME_DIR" ]; then
    /bin/rm -f "$HOME_DIR/Library/Preferences/com.magsleep.MagSleep.plist"
    /bin/rm -rf "$HOME_DIR/Library/Logs/MagSleep" \
        "$HOME_DIR/Library/Caches/com.magsleep.MagSleep" \
        "$HOME_DIR/Library/HTTPStorages/com.magsleep.MagSleep" \
        "$HOME_DIR/Library/Saved Application State/com.magsleep.MagSleep.savedState" \
        "$HOME_DIR/Library/Application Support/MagSleep"
fi

if [ -n "$APP_BUNDLE" ]; then
    /bin/rm -rf "$APP_BUNDLE"
fi
