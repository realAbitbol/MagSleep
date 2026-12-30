## Usage

1. On first launch, MagSleep opens the **Welcome to MagSleep** onboarding window. Choose **Sleep Mode** or **Always Off**, optionally enable **Launch at Login**, then click **Install & Start** to install the root helper and enter your admin password once.
2. After installation, click the menu bar icon and choose an exclusive mode at any time:
   - **Sleep Mode** — LED off while the Mac sleeps, restored to macOS on wake (recommended)
   - **Night Schedule** — LED off from sunset to sunrise, macOS control during the day
   - **Always Off** — LED stays off at all times
3. Optionally enable **Launch at Login** from the menu so MagSleep starts automatically.

That's it. Sleep and wake are handled automatically. **Quit MagSleep** returns the LED to macOS and suspends control; reopening the app resumes the last selected mode.

### Menu reference

| Item | Action |
|------|--------|
| **Sleep Mode** | LED off while the Mac sleeps, restored to macOS on wake |
| **Night Schedule** | LED off from sunset to sunrise, macOS control during the day |
| **Always Off** | LED stays off at all times (re-asserted even after plug-in/unplug) |
| **Launch at Login** | Start MagSleep when you log in |
| **Check for Updates…** | Check for app updates via Sparkle (also checked automatically twice a day); disabled when the updater cannot start |
| **Set agent notifications** | Open a window with a copy-paste prompt for an AI agent; **Copy** copies the instructions and closes the window |
| **Update Helper…** | Shown only when the installed helper differs from the helper bundled with this app; reinstalls it with an admin prompt |
| **Uninstall MagSleep…** | Full cleanup, then quit |
| **Buy me a coffee** | [ko-fi.com/realabitbol](https://ko-fi.com/realabitbol) |
| **About MagSleep…** | App version and helper status |
| **Quit MagSleep** | Restore the LED to macOS, suspend MagSleep, and quit (reopening resumes the selected mode) |

Mode items are disabled with an explanatory tooltip when the helper is not installed, not running, or needs an update. When the installed helper is outdated, the menu-bar icon switches to a download arrow with the tooltip **Helper update available**, and the **Update Helper…** item appears in the menu. Mode changes are also disabled while an install/reconnect is in progress; **Check for Updates…** is disabled with an explanatory tooltip if the Sparkle updater failed to start.

### Dormant state when MagSafe is unplugged

If the MagSafe cable is unplugged — including when MagSleep is launched with it unplugged — the helper enters a dormant state instead of issuing SMC writes. The menu bar shows `cable.connector.horizontal` with **Dormant — MagSafe unplugged**, and the menu header shows `MagSleep v… — Dormant (MagSafe unplugged)`. Mode items remain selectable; the chosen mode applies automatically when the cable is reconnected. `get led status` returns `dormant (MagSafe unplugged)`.

## Agent notifications

AI agents can signal through the MagSafe LED with the bundled `magsleep-agent` CLI:

- `magsleep-agent needs-input` — amber blink for up to 5 minutes or until cleared
- `magsleep-agent done` — green blink for 5 seconds, then resumes an unexpired waiting `needs-input` or restores the selected mode
- `magsleep-agent clear` — clear the current signal

`needs-input` persists for up to 5 minutes and auto-clears if not manually cleared; `done` overlays green for 5 seconds, then a waiting `needs-input` resumes; a new `needs-input` cancels an active `done`; `clear` clears both. An active signal overrides the selected mode (including display sleep); signals are ignored while MagSleep is suspended by Quit. See [AGENT_SIGNALS.md](AGENT_SIGNALS.md) for setup instructions and `agent_notifications.txt` for paste-ready agent guidance.

## How it works

```text
Mac goes to sleep  →  helper writes ACLC = 1  →  MagSafe LED off
Mac wakes up       →  helper writes ACLC = 0  →  macOS controls the LED again
```

MagSleep is a lightweight AppKit menu bar app plus a privileged LaunchDaemon. The daemon serves app requests over a unix socket (`/var/run/magsleep.sock`, request/ack, no socket polling), listens for system sleep/wake (`IORegisterForSystemPower`), re-asserts the active LED mode every 3 seconds so **Always Off** stays off even when you plug in or unplug the charger, and runs a 1-second display check. It writes the MagSafe LED SMC key `ACLC`; root is required for SMC writes, which is why the first mode selection asks for your password once. If the MagSafe cable is unplugged, the helper enters a dormant state: it skips LED writes, shows `cable.connector.horizontal` with **Dormant — MagSafe unplugged** in the menu bar, and resumes the selected mode automatically when the cable is reconnected. Quitting the app suspends control and restores the LED to macOS; reopening the app resumes the configured mode.

**Display-off detection (Sleep Mode):** the LED turns off when the Mac sleeps **or** when the displays sleep. On Apple Silicon the daemon polls the built-in panel's brightness (`IOMobileFramebuffer`, `IOMFBBrightnessLevel`) once per second: zero means displays asleep, nonzero means awake. External display brightness is ignored because external framebuffer shims keep a nonzero `IOMFBBrightnessLevel` registry value during display sleep, so they cannot signal sleep. With the lid closed on an external display (clamshell), the internal panel is off by definition, so the daemon treats the reading as unknown and does not auto-detect external-only display sleep; full system sleep still turns the LED off normally.

| `ACLC` | Meaning |
|--------|---------|
| `0` | System control (amber / green as usual) |
| `1` | Off |
| `3` | Green |
| `4` | Amber |

MagSafe LED control is undocumented. A macOS or firmware update may change or break it.
