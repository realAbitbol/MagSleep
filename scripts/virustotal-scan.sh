#!/bin/bash
# Uploads a file to VirusTotal, waits for the analysis verdict, and prints the
# result as key=value lines:
#   sha256=…            permalink=… (results page, always printed)
#   status=skipped|submitted|failed|completed
#   verdict=0 malicious / N engines   (completed)
#   badge=0%20malicious%2FN           (completed, URL-encoded for shields.io)
#
# Usage: scripts/virustotal-scan.sh <file>
# Env:   VIRUSTOTAL_API_KEY  (required; missing -> status=skipped, exit 0)
#
# The API key is fed to curl on stdin (`-H @-`) rather than as an argument: a
# process's argv is world-readable via `ps` for the lifetime of the call, which
# is exactly the leak this project avoids for the Sparkle key (see
# sign-appcast.sh). Note this script also *borrows* the API key env var — it is
# injected from the environment by the caller.
#
# Best-effort by design: the permalink is derivable from the local sha256, so
# even a total VirusTotal failure still yields a proof link, and the script
# always exits 0 — a release is never blocked by VirusTotal.
set -euo pipefail

FILE="${1:-}"
if [ -z "$FILE" ] || [ ! -f "$FILE" ]; then
    echo "error: usage: scripts/virustotal-scan.sh <file>" >&2
    exit 2
fi

# The permalink is derivable from the local sha256 alone, so it is computed
# before the key check — even a skipped scan still yields a proof link.
sha256_file() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        shasum -a 256 "$1" | awk '{print $1}'
    fi
}
SHA="$(sha256_file "$FILE")"
if ! [[ "$SHA" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: sha256 did not return a valid digest" >&2
    exit 2
fi
echo "sha256=$SHA"
echo "permalink=https://www.virustotal.com/gui/file/$SHA/detection"

if [ -z "${VIRUSTOTAL_API_KEY:-}" ]; then
    echo "status=skipped"
    echo "reason=VIRUSTOTAL_API_KEY not set"
    exit 0
fi

API="https://www.virustotal.com/api/v3"

# Any value derived from a network response is untrusted. Strip CR/LF and all
# other control/non-printable characters and cap the length so a hostile API
# body can never inject a second key=value line (or terminal escape) into the
# output the release workflow parses.
sanitize_value() {
    LC_ALL=C tr -cd '[:print:]' | cut -c1-200
}

# Parse a single scalar field out of a VirusTotal JSON response. Non-scalar
# values become empty: callers only expect scalar ids/statuses/messages.
json_field() {
    # $1 = JSON text, $2 = dotted path, e.g. "data.attributes.status"
    python3 -c '
import json, sys
def lookup(obj, path):
    for key in path.split("."):
        if not isinstance(obj, dict) or key not in obj:
            return ""
        obj = obj[key]
    if isinstance(obj, bool) or not isinstance(obj, (str, int, float)):
        return ""
    return str(obj).replace("\r", " ").replace("\n", " ")
print(lookup(json.loads(sys.argv[1]), sys.argv[2]))
' "$1" "$2" 2>/dev/null || true
}

UPLOAD_JSON="$(printf 'x-apikey: %s\n' "$VIRUSTOTAL_API_KEY" | curl -sS --max-time 30 \
    --retry 2 --retry-delay 2 -X POST \
    -H @- \
    -F "file=@$FILE" \
    "$API/files" 2>/dev/null || true)"

ANALYSIS_ID="$(json_field "$UPLOAD_JSON" "data.id")"
# Analysis ids have varied formats across API revisions, so accept any bounded
# printable ASCII token and percent-encode it when building the poll URL. Do
# not narrow this to base64: VirusTotal has returned ids containing punctuation
# outside that alphabet, which previously caused every upload to be rejected.
if ! python3 - "$ANALYSIS_ID" <<'PYID'
import sys
s = sys.argv[1]
raw = s.encode("utf-8")
if not (1 <= len(raw) <= 1024) or s in (".", ".."):
    raise SystemExit(1)
if any(ord(c) < 0x20 or ord(c) == 0x7f for c in s):
    raise SystemExit(1)
PYID
then
    echo "status=failed"
    ERROR_MESSAGE="$(json_field "$UPLOAD_JSON" "error.message" | sanitize_value)"
    ERROR_CODE="$(json_field "$UPLOAD_JSON" "error.code" | sanitize_value)"
    ID_LENGTH="${#ANALYSIS_ID}"
    if [ -n "$ERROR_MESSAGE" ]; then
        printf 'reason=upload did not return a valid analysis id (%s)\n' "$ERROR_MESSAGE"
    elif [ -n "$ERROR_CODE" ]; then
        printf 'reason=upload did not return a valid analysis id (%s)\n' "$ERROR_CODE"
    else
        printf 'reason=upload did not return a valid analysis id (empty or invalid id, length %s)\n' "$ID_LENGTH"
    fi
    exit 0
fi

# Poll until completed. Public API allows 4 req/min; polling every 25s keeps
# comfortably under it (upload + polls = ~2.4 req/min). The 12-poll cap and
# wall-clock deadline are safety valves for a VirusTotal outage — a normal
# analysis finishes in ~1-2 min. Transient network errors yield an empty
# result: three consecutive empties abort early instead of wasting the window.
ANALYSIS_ID_URL="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$ANALYSIS_ID")"
POLLS=12
EMPTY_IN_A_ROW=0
DEADLINE=$((SECONDS + 300))
for _ in $(seq 1 "$POLLS"); do
    if [ "$SECONDS" -ge "$DEADLINE" ]; then
        break
    fi
    sleep 25
    if [ "$SECONDS" -ge "$DEADLINE" ]; then
        break
    fi
    RESULT="$(printf 'x-apikey: %s\n' "$VIRUSTOTAL_API_KEY" | curl -sS --max-time 20 \
        --retry 1 --retry-delay 1 \
        -H @- \
        "$API/analyses/$ANALYSIS_ID_URL" 2>/dev/null || true)"
    STATUS="$(json_field "$RESULT" "data.attributes.status")"
    if [ -z "$STATUS" ]; then
        EMPTY_IN_A_ROW=$((EMPTY_IN_A_ROW + 1))
        if [ "$EMPTY_IN_A_ROW" -ge 3 ]; then
            echo "status=submitted"
            echo "reason=analysis unreachable (VirusTotal network errors)"
            exit 0
        fi
        continue
    fi
    EMPTY_IN_A_ROW=0
    if [ "$STATUS" = "completed" ]; then
        if ! python3 - "$RESULT" <<'PY'
import json, re, sys
from urllib.parse import quote

data = json.loads(sys.argv[1])
stats = data["data"]["attributes"]["stats"]
if not isinstance(stats, dict):
    raise SystemExit(1)
total = 0
for value in stats.values():
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise SystemExit(1)
    total += value
malicious = stats.get("malicious", 0)
if isinstance(malicious, bool) or not isinstance(malicious, int) or malicious < 0:
    raise SystemExit(1)
verdict = f"{malicious} malicious / {total} engines"
badge = quote(f"{malicious} malicious/{total}", safe="")
if not re.fullmatch(r"[0-9]+ malicious / [0-9]+ engines", verdict):
    raise SystemExit(1)
if not re.fullmatch(r"[A-Za-z0-9%._~-]+", badge):
    raise SystemExit(1)
print("status=completed")
print(f"verdict={verdict}")
print(f"badge={badge}")
PY
        then
            echo "status=failed"
            echo "reason=malformed VirusTotal result payload"
            exit 0
        fi
        exit 0
    fi
    case "$STATUS" in
        queued|in-progress)
            ;;
        *)
            # Only the documented pending statuses are allowed to keep polling;
            # any other non-empty status is unrecognised and fails closed.
            SAFE_STATUS="$(printf '%s' "$STATUS" | sanitize_value)"
            echo "status=failed"
            printf 'reason=unexpected analysis status (%s)\n' "$SAFE_STATUS"
            exit 0
            ;;
    esac
done

# Poll cap reached while VirusTotal still reports a pending analysis.
echo "status=submitted"
echo "reason=analysis still pending after the poll cap (VirusTotal may be slow)"
exit 0
