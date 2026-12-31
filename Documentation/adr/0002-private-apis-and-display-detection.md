# ADR 0002: Undocumented/private APIs and display-off detection

- Status: Accepted
- Date: 2026-12-28

## Context

MagSleep's job is to turn off the MagSafe charging LED while the Mac sleeps and restore macOS
control on wake (and, in Always Off / Night Schedule modes, keep it off explicitly). That requires
interfaces macOS does not document or expose through supported app APIs:

- **MagSafe LED control:** the `ACLC` key in the AppleSMC IOKit interface (`IOConnectCallStructMethod`).
  Values observed: `0` = macOS control, `1` = off, `3` = green, `4` = amber. Writes require root, so
  they live in a privileged LaunchDaemon, not the user app.
- **System sleep/wake:** supported `IORegisterForSystemPower` notifications (including
  `kIOMessageCanSystemSleep` → `IOAllowPowerChange`). IOPS power-source notifications did not fire
  for MagSafe unplug/replug while another AC source (Studio Display) was connected, so the helper
  polls MagSafe `ConnectionActive` every second and enters a dormant state while unplugged; the
  3-second re-assert watchdog covers other missed display/power transitions.
- **Night schedule:** `corebrightnessdiag sunschedule` (undocumented diagnostic tool, located under
  `/usr/libexec/` on newer macOS or `/usr/bin/` older) gives sunset/sunrise. When absent, unparseable,
  or timed out, the daemon falls back to a local 20:00–07:00 window.
- **Display sleep:** the app's daemon has no GUI session, so NSWorkspace display callbacks are
  unavailable; `CGDisplayIsAsleep` polling was verified from a root LaunchDaemon to detect display
  sleep for all online displays, including external displays in clamshell. The previously used
  `IODisplayWrangler` IOKit interest notifications
  (`kIOMessageDeviceWillPowerOff`/`kIOMessageDeviceHasPoweredOn`) were verified on macOS 27.3.1 to
  never deliver display-power messages, and `CGDisplayRegisterReconfigurationCallback` plus external
  `IOMobileFramebufferShim` interests emitted no display-sleep events. Other probed avenues
  (`IODisplayWrangler` dynamic-store keys, powerd/SkyLight) were dead ends.
- **Live power state:** `State:/IOKit/PowerManagement/CurrentSystemPower` in the dynamic store does
  not exist on current macOS. `IOPMrootDomain`'s `IOPowerManagement` registry dictionary
  (`CurrentPowerState` vs `MaxPowerState`) is the source `pmset -g systemstate` uses and is readable
  from a daemon.

Real-world precedent: SleepWatcher 2.2.1-applesilicon detects display sleep by polling
`IOMobileFramebuffer` brightness. On Apple Silicon, the built-in panel exposes
`IOMFBBrightnessLevel` (CFNumber): nonzero when displays are on (e.g. ~10.9M), exactly `0` during
`pmset displaysleepnow` and idle display sleep, returning to nonzero on wake. External framebuffer
shims (`external = true`, `dispext0`…) keep nonzero brightness during display sleep, so they cannot
be used as a sleep signal. A root LaunchDaemon probe verified on macOS 27.3.1 that
`CGDisplayIsAsleep` returns `1` for all online displays during display sleep, including external
displays in clamshell; `CGDisplayRegisterReconfigurationCallback`, `IODisplayWrangler`, and external
`IOMobileFramebufferShim` interest notifications delivered no display-sleep events.
`IOPMrootDomain` exposes `AppleClamshellState` (bool) for the framebuffer fallback path.

## Decision

Use undocumented/private interfaces only where no supported equivalent exists, isolate their
parsing/decisions in pure, unit-tested Core types, and degrade gracefully when they are absent.

1. **MagSafe LED:** continue writing `ACLC` via the root helper's `MagSafeLED` API. `0` is always
   restored before exit/uninstall; failed writes drop and retry the persistent SMC connection.
2. **Sleep/wake:** use `IORegisterForSystemPower` for system sleep/wake and seed the sleep flag once
   at startup from the `sleepimage` heuristic. The 3-second re-assert watchdog handles other missed
   transitions; the 1-second MagSafe poll and dormant state handle charger plug/unplug (IOPS is not
   used). Power-notification registration failure degrades to display polling and socket control
   rather than aborting the daemon.
3. **Watchdog live state:** while it believes the system is asleep, the 3s re-assert timer reads
   `IOPMrootDomain`'s `IOPowerManagement` (`CurrentPowerState == MaxPowerState` = awake; lower =
   asleep/not fully awake; missing/invalid = unknown). A positive awake result clears a stale sleep
   flag (and display-asleep flag) via `DaemonLEDState.heal_stale_sleep`; unknown never produces a false
   awake. `system_is_awake` holds the pure mapping.
4. **Display-off detection (primary):** poll `CGDisplayIsAsleep` for all online displays every
   second; all asleep means display sleep, including external displays and clamshell. If
   `CGDisplayIsAsleep` is unavailable, enumerate `IOMobileFramebuffer` services. If an
   internal panel (`external != true`) exposes `IOMFBBrightnessLevel`, poll every 1 second and let
   `is_display_asleep(framebuffers, clamshell_state)` decide:
   - any internal brightness `> 0` → displays awake (`false`);
   - all internal brightness `0` → displays asleep (`true`);
   - clamshell (`AppleClamshellState == true`) **and** an external framebuffer exists → unknown
     (`nil`) in the fallback path, keep current state; the primary `CGDisplayIsAsleep` path
     detects external-only display sleep in clamshell (verified in a root LaunchDaemon);
   - no internal framebuffer or malformed brightness → unknown (`nil`).
   External framebuffer brightness is ignored. The poll runs while suspended by Quit as well, but
   periodic SMC writes are skipped; a transition from a forced color to system control is restored
   immediately, and reopening the app resumes the tracked state.
5. **Display-off fallback:** if `CGDisplayIsAsleep` is unavailable for all online displays, use the
   internal framebuffer brightness path; if no internal framebuffer exists, seed the display state
   from `CGMainDisplayID`/`CGDisplayIsAsleep` (best effort) and fall back to legacy
   `IODisplayWrangler` interest notifications (`deviceWillPowerOff` /
   `deviceHasPoweredOn`) so systems exposing only that path retain prior behavior.
6. **Sun schedule:** fetch `corebrightnessdiag sunschedule` from `/usr/libexec` or `/usr/bin`
   through `BoundedProcess` (4s timeout), trying each candidate until one parses; refresh at the
   next parsed sunrise/sunset, with a 30-minute fallback when transition times are unavailable;
   trigger an immediate refresh on system wake, invalidate schedules whose date is stale, and fall
   back to a local 20:00–07:00 night window on absence/parse failure/timeout. The worker blocks on
   a request pipe instead of polling; failures retain the last good schedule (or use the fallback
   window when none was loaded).
7. **Diagnostics:** expose a read-only `magsleep-helper --status` JSON snapshot and `make doctor`
   (`scripts/doctor.sh`, no sudo) so support can inspect installed/bundled helper hashes/revisions,
   socket/launchd state, config, xattrs, and codesign without privileged writes. Helper operations,
   mode-request failures, Launch at Login changes, and Sparkle load/start failures are appended to
   `~/Library/Logs/MagSleep/app.log`; helper stderr is launchd's `/Library/Logs/MagSleep/helper.log`.

## Privacy and security posture

- No telemetry and no network activity beyond Sparkle's update check (and user-initiated links);
  display/power enumeration, sun-schedule parsing, and SMC traffic stay local.
- The privileged daemon's only socket is `/var/run/magsleep.sock` (mode 0666, root-owned); every
  request is authorized by `getpeereid` against the console user and fails closed when the console
  user cannot be determined. The status one-shot (`--status`) and doctor are read-only and never
  modify the SMC, config, or socket (they only read config/status files).
- Reading registry properties and polling framebuffer brightness requires no additional entitlement;
  writing `ACLC` requires root and is confined to the small privileged helper, invoked via a bundled
  script with `do shell script … with administrator privileges` after a clean environment is
  established and staged bundle/helper cdhash/plist-hash verification passes (see ADR 0001 and
  SECURITY.md).
- Private APIs can change or disappear in any macOS or firmware update. The code therefore treats
  missing services/properties as unknown/fallback rather than failing the daemon, bounds every
  private subprocess, and keeps decisions unit-tested (`blood/core/state_tests.blood`,
  `blood/core/sun_schedule_tests.blood`, `blood/core/core_tests.blood`,
  `blood/helper/helper_tests.blood`). If `ACLC` or the display signal changes, the consequence is
  degraded LED/display handling, not a privilege or data exposure.

## References

- `blood/helper/power.blood` (`Daemon`, display polling/fallback, sun refresh, watchdog heal)
- `blood/helper/main.blood` (`--status`, entry)
- `blood/core/display_power_state.blood`, `daemon_led_state.blood`, `sun_schedule.blood`,
  `smc.blood`
- `blood/core/state_tests.blood`, `sun_schedule_tests.blood`, `blood/helper/helper_tests.blood`
- `scripts/doctor.sh`, `Makefile` (`doctor`)
