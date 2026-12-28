# Architecture

## Pattern Overview

Two-process daemon architecture written in Blood 0.0.25: an unprivileged AppKit menu bar app paired with a privileged root LaunchDaemon, communicating over a unix-domain socket with newline-delimited JSON, sharing `magsleep.core`.

**Key Characteristics:**
- **Unprivileged app + privileged daemon split.** The app never touches the SMC or privileged paths directly. Privileged operations (install/uninstall) run bundled shell scripts via AppleScript `do shell script … with administrator privileges`; everything else is a socket request to the daemon.
- **Shared pure core (`MagSleepCore`).** Protocol types, config model, state transitions, and the LED decision live in one library so the app and daemon can never drift. The daemon performs side effects from pure outcomes.
- **Event-driven daemon.** Sleep/wake via `IORegisterForSystemPower`, display sleep via IODisplayWrangler interest notifications (the only mechanism that works from a system daemon with no GUI session), power-source changes via `IOPSNotificationCreateRunLoopSource`, plus a 3s re-assert watchdog and a 30-min sun-schedule timer.
- **One connection per request.** The socket carries a single request line and returns a single response line (request/ack, no polling, short timeouts on the client).
- **SMC writes require root.** The daemon keeps one persistent `SMC.Connection` (no open/close churn); when Disabled it does zero SMC traffic.
- **Fail closed.** Peer authorization via `getpeereid` against the console user; unknown/undeterminable peers are rejected.

## Layers

**MagSleepCore (shared library):**
- Purpose: Single source of truth for the wire protocol, config model, state transitions, the AppleSMC client, and the plumbing both processes use.
- Location: `Sources/MagSleepCore/`
- Contains: SMC client (`SMC.swift`), paths/constants/config types (`Constants.swift`), pure state transitions + LED decision (`DaemonState.swift`), user-facing mode mapping (`LEDMode.swift`), socket protocol types (`SocketProtocol.swift`), pure request dispatch (`SocketCommandHandler.swift`), the socket server + its pure framing/authorization rules (`SocketServer.swift`, `SocketFraming.swift`, `PeerAuthorization.swift`), fd-level socket helpers (`UnixSocket.swift`), bounded subprocess runner (`BoundedProcess.swift`), helper versioning (`HelperVersioning.swift`, `MachOContentHash.swift`), sun-schedule parsing (`SunSchedule.swift`).
- Depends on: Foundation, IOKit, CryptoKit, Darwin only. No AppKit, no Sparkle.
- Used by: the `MagSleep` app target, the `magsleep-helper` executable, and `MagSleepCoreTests`.

**MagSleep.app (user process):**
- Purpose: Menu bar UI; installs/updates the helper, applies modes, manages Launch at Login, checks for updates.
- Location: `Sources/MagSleep/`
- Contains: Entry point (`MagSleepApp.swift`), helper lifecycle + socket client (`HelperManager.swift`), low-level socket client (`HelperConnection.swift`), menu UI + config watch (`StatusItemController.swift`), first-run onboarding window (`OnboardingWindowController.swift`), Sparkle updater (`UpdateManager.swift`), kqueue directory watch (`DirectoryWatcher.swift`), AppleScript/Shortcuts bridge (`AppleScriptCommands.swift`).
- Depends on: `MagSleepCore`, Sparkle, AppKit, ServiceManagement.
- Used by: the user (menu bar), Shortcuts/AppleScript (via the sdef).

**magsleep-helper (root LaunchDaemon):**
- Purpose: Owns the MagSafe LED. Turns it off on sleep, restores on wake, serves app requests over the socket.
- Location: `Sources/MagSleepHelper/`
- Contains: `PowerDaemon` (sleep/wake + power-source events, config, LED control). The socket server it drives lives in `MagSleepCore` (`SocketServer.swift`) so it is reachable from the unit-test suite.
- Depends on: `MagSleepCore`, IOKit, SystemConfiguration, os.log. Runs as root via `packaging/com.magsleep.helper.plist` (`KeepAlive` with `SuccessfulExit: false`).
- Used by: the app (socket requests), launchd.

**Packaging & scripts (build/runtime):**
- Purpose: Assemble the `.app` bundle, install/uninstall the helper, drive releases.
- Location: `packaging/`, `scripts/`
- Contains: `Info.plist` template (version/build substituted at build time), LaunchDaemon plist, AppleScript sdef, `build-app.sh`/`build-dmg.sh`, `install-helper.sh`/`uninstall-helper.sh` (bundled at build time and invoked at runtime), release/signing/scanning scripts.
- Depends on: `swift build`, `codesign`, `launchctl`, `osascript`.

## Data Flows

**Mode / enable / disable / night-schedule request (app → daemon):**
1. Menu item, Shortcut, or AppleScript invokes `HelperManager.apply(_:)` or `setNightSchedule(_:)` — `Sources/MagSleep/HelperManager.swift`
2. `sendRequest` dispatches `HelperConnection.send(command)` off the main thread — `Sources/MagSleep/HelperConnection.swift`
3. Client encodes a `SocketRequest(id:cmd:)` as one JSON line and writes it to `/var/run/magsleep.sock` via `UnixSocket.writeAll` — `Sources/MagSleepCore/SocketProtocol.swift`, `Sources/MagSleepCore/UnixSocket.swift`
4. The daemon's `SocketServer` accepts the connection, reads the bytes, and frames the line (`SocketFraming`); it resolves the peer uid via `getpeereid` — `Sources/MagSleepCore/SocketServer.swift`, `Sources/MagSleepCore/SocketFraming.swift`
5. `PowerDaemon.handleSocketRequest` rejects non-console peers via the pure `PeerAuthorization` rule (fails closed), then calls the pure `SocketCommandHandler.handle` — `Sources/MagSleepHelper/MagSleepHelperMain.swift`, `Sources/MagSleepCore/PeerAuthorization.swift`, `Sources/MagSleepCore/SocketCommandHandler.swift`
6. On success the daemon persists the new config (atomic plist write), calls `applyMode()`, and replies with a `SocketResponse` echoing the new config; the client surfaces `response.ok`/`error` on the main queue — real results, no optimistic success.

**Sleep/wake (daemon):**
1. `IORegisterForSystemPower` delivers `systemWillSleep` / `systemHasPoweredOn` (and `canSystemSleep`, which is always acknowledged via `IOAllowPowerChange`) — `Sources/MagSleepHelper/MagSleepHelperMain.swift`
2. `handlePowerMessage` flips `isSleeping`/`isDisplayAsleep` and calls `applyMode()`
3. `applyMode()` computes `LEDTarget.color(for:isSystemSleeping:isDisplayAsleep:isNight:)` and writes the color over the persistent SMC connection — `Sources/MagSleepCore/DaemonState.swift`, `Sources/MagSleepCore/SMC.swift`
4. Writes are deduped: re-writing `.system` when the last write was `.system` is skipped (pure SMC churn), while `.off` is always re-asserted (macOS flips the wire value on plug/unplug).

**Display sleep (daemon):**
- IODisplayWrangler interest notifications (`kIOMessageDeviceWillPowerOff`/`kIOMessageDeviceHasPoweredOn`) update `isDisplayAsleep` → `applyMode()`. This is the mechanism that works from a bare system daemon (NSWorkspace/CGDisplay callbacks require a GUI session).

**AppleScript:** sdef cocoa classes resolved to registered `NSScriptCommand` subclasses; `get led status`/details perform live config/socket/hash reads; mode commands send socket requests; failures set error number -1700 and message.

**Re-assert watchdog (daemon):**
- A 3s timer re-applies the active mode and also retries a failed socket bind + checks the socket file exists (self-healing `/var/run` cleanup). The dedup rule keeps this near-zero SMC traffic.

- Ad-hoc signing; bundle signature + helper cdhash pin validated by installer; missing/malformed pin refuses build/install.
- Fail-closed peer authorization: uid 0 allowed, nil console allowed only for root, otherwise peer uid == console uid.
- Config writes atomic (temp + rename) 0644; daemon heals corrupt/missing config with default.
- Sparkle framework integrity pinned via `scripts/fetch-sparkle.sh` SHA-256; EdDSA key checked by Blood verifier before signing appcast.

**Helper install (app → admin script):**
1. Onboarding window or upgrade prompt calls `HelperManager.install`/`enable` — `Sources/MagSleep/OnboardingWindowController.swift`
2. `runPrivilegedScript` wraps `install-helper.sh <resources> <user> <revision>` in an osascript admin prompt, run via `BoundedProcess` (180s timeout) — `Sources/MagSleep/HelperManager.swift`
3. `install-helper.sh` verifies the app bundle signature and the bundled helper's cdhash against `helper-cdhash.txt` before touching anything, serializes installs with `lockf`, bootouts the old job, installs binary + plist, strips quarantine xattrs, re-signs ad-hoc at the final path, bootstraps with retries, and writes `helper-version.txt` only on success — `scripts/install-helper.sh`
4. `confirmConnection` polls the socket for up to 15s (1s interval) so the UI hourglass lasts until the daemon actually answers.

- `blood test blood/core`: 41 tests covering config, protocol, SMC layout, framing, auth, command handler, live socket server (one request, split write, oversized, idle sweep, restart/rebind, 32-client cap), client acks/errors/timeouts/oversized, bounded process, Mach-O thin/fat hash + lipo fixture, helper lifecycle, sun schedule/day-night, daemon LED/display state.
- `blood check blood/core blood/helper blood/app blood/tools/verify-key` (and root workspace) clean.
- `scripts/build-app.sh` reproducible payload verification (CI two clean builds), cdhash pin, `bash -n`, YAML parse, `plutil -lint`, `scripts/doctor.sh`.
- Manual privileged/UI smoke remains manual by design.

- `build-app.sh` embeds the helper revision (last commit touching `Sources/MagSleepHelper`, `Sources/MagSleepCore`, `packaging/com.magsleep.helper.plist`, `scripts/install-helper.sh`) as `helper-revision.txt` and the signed binary's cdhash as `helper-cdhash.txt`. On launch the app compares **content hashes** of the installed vs bundled helper binary first (`MachOContentHash`, signing-independent) and falls back to the recorded revision when binaries can't be read — `Sources/MagSleep/HelperManager.swift`, `Sources/MagSleepCore/HelperVersioning.swift`, `Sources/MagSleepCore/MachOContentHash.swift`. A mismatch triggers an update prompt.
- Purpose: The user-facing three-state concept (Sleep / Always Off / Disabled) shared by the menu, Shortcuts, and AppleScript.
- Purpose: The daemon's unix-domain socket server, split so its rules are testable: `SocketFraming` decides "what did those bytes mean?" (line vs incomplete vs too large), `PeerAuthorization` decides who may connect (pure, fail-closed), and `SocketServer` owns the fd plumbing (accept, 32-client cap, 10s idle sweep, self-healing rebind).
- Pattern: SIGTERM → SIGKILL escalation; poll-bounded pipe drains that re-check the deadline (a grandchild inheriting a write end can't block past the deadline).
**`HelperVersioning` / `MachOContentHash`:**
- Location: `Sources/MagSleepCore/HelperVersioning.swift`, `Sources/MagSleepCore/MachOContentHash.swift`
- Pattern: Content-hash comparison is primary (signing-independent — hashes everything up to the code signature with the signature-tracking load-command fields zeroed, so re-signed identical binaries hash equal); revision comparison is the fallback when hashes are unavailable.
- Triggers: launchd `RunAtLoad`/`KeepAlive`; also invoked with `--reset` by `uninstall-helper.sh`
- Responsibilities: `--reset` restores the LED to macOS control and exits 0; otherwise `PowerDaemon().run()` — config load (healing missing/corrupt config), sleep-state seeding from the `sleepimage` mtime + dynamic store, signal handlers (restore `.system`, exit 1 so KeepAlive revives), power/display/power-source notifications, socket server, sun-schedule timer, 3s re-assert timer.
**AppleScript/Shortcuts bridge:**
- Triggers: `set led mode <sleep|alwaysOff|disabled>`, `turn LED off`, `turn LED on`, `get led status`
- Responsibilities: Convert sdef commands to `LEDMode.socketCommand` and send synchronously (off-main send + semaphore wait to avoid a main-thread deadlock); `get led status` reuses a shared `HelperManager` and reads config from disk without a blocking socket probe.
- **Config:** Missing/corrupt config falls back to `DaemonConfig.default`; the daemon rewrites defaults to disk so a corrupt file is healed. `nightScheduleEnabled` defaults to false for pre-1.3 configs.
- **Socket server:** Oversized requests (> 4096 bytes) close the connection; at most 32 concurrent clients; idle clients are swept after 10s; a missing socket file is rebound from the re-assert timer. Both processes ignore SIGPIPE so a peer disconnect surfaces as a failed request instead of killing the process.
- **Subprocesses:** Bounded — 180s for privileged scripts (a left-open admin prompt must not block a worker forever), 10s for sun-schedule fetches, with SIGTERM→SIGKILL escalation.
- **Update detection:** Falls back to the recorded revision when binaries can't be read; "unknown" embedded revision (no git at build time) keeps the legacy always-reinstall behavior.
**Logging:** `os.log` `Logger` (subsystem `com.magsleep.helper`, categories `daemon` and `socket`). SMC failure logs are throttled to avoid 3s-tick spam; peer uids are logged with `privacy: .public`.
**Caching:** `SMC.Connection` caches key-info lookups; the sun schedule is refreshed on a 30-min timer; the app probes daemon liveness per refresh (cheap socket connect, no pgrep).
**Storage:** Root-owned `/Library/Preferences/MagSleep/config.plist` (atomic writes, 0644 so the app can read it), `helper-version.txt` next to it, socket at `/var/run/magsleep.sock` (0666). The bundle embeds `helper-revision.txt`, `helper-cdhash.txt`, and `build-info.json` (builder provenance).
**Signing/trust:** `install-helper.sh` verifies the enclosing bundle's signature and the bundled helper's cdhash pin before any privileged write; the installed binary is re-signed ad-hoc at its final path (launchd validates signatures at the path it reads). Helper binary comparison uses a signing-independent content hash, not cdhash (codesign versions differ across machines).