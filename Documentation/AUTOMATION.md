## Automation

MagSleep is scriptable from **AppleScript** — it goes through the same socket requests as the menu items, so no helper reinstall is involved.

**AppleScript** (e.g. in Script Editor):

```applescript
tell application "MagSleep"
    set led mode "alwaysOff"   -- "sleep" | "nightSchedule" | "alwaysOff"
    turn LED off
    get led status
    get led status details
end tell
```

`get led status` returns a short human-readable sentence from a live socket probe at query time. It returns `dormant (MagSafe unplugged)` when the cable is disconnected, and reports the helper state when it is not running or not installed. `get led status details` is an additive structured record with these fields:

| Field | Meaning |
|-------|---------|
| `installed` | Whether the privileged helper is installed |
| `running` | Whether the helper daemon answered at query time |
| `mode` | Active mode: `sleep`, `nightSchedule`, or `alwaysOff` |
| `helperUpToDate` | Whether the installed helper matches the bundled one (omitted when no helper is installed, and while an installed helper's comparison is still pending; once complete, queries report the boolean) |
