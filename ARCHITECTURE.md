# Architecture

## Pattern Overview

Two-process daemon architecture written in Blood 0.0.29: an unprivileged AppKit menu bar app paired with a privileged root LaunchDaemon, communicating over a unix-domain socket with newline-delimited JSON, sharing `magsleep.core`.

Key characteristics:
- **Unprivileged app + privileged daemon split.** The app performs only a read-only AppleSMC capability probe at launch; all SMC writes live in the helper. Privileged install/uninstall run bundled shell scripts via `osascript` with a clean, explicit environment; exclusive mode changes are socket requests, and quitting the app sends a suspend request that restores the LED to macOS.
- **Shared core.** Protocol, config codec/store, pure state machines, SMC client, socket server/client, Mach-O hash, lifecycle rules and bounded process runner live in `blood/core` and are unit-tested.
- **Event-driven + bounded timers.** `IORegisterForSystemPower`, 1s `CGDisplayIsAsleep` poll across all online displays (fallback to internal framebuffer brightness / `IODisplayWrangler`), 3s re-assert/socket self-heal, and a sun schedule refresh scheduled at the next parsed sunrise/sunset (30m fallback, immediate refresh on wake) through a blocking pipe-driven off-main worker. App install/uninstall and connection confirmation run on a libdispatch worker with main-queue completion.
- **One connection per request**; 4096-byte request cap; unauthorized peers rejected at accept before consuming client slots; peer uid via `getpeereid` vs console uid, fail closed; client timeouts 1s connect / 4s response, with 3 attempts on transient response timeout; readiness probes require a `ping` response, not just a successful connect.
- **SMC writes require root**; daemon keeps one persistent `SMC.Connection` and writes `ACLC` only when needed (dedup system writes; display/agent changes and the 3s watchdog re-assert the active target). While suspended by Quit it writes the system color once, skips periodic re-asserts, and resumes on the next mode request. When the MagSafe cable is unplugged (polled 1s via `AppleHPMInterfaceType11` `ConnectionActive`), the daemon enters a dormant state: no SMC writes, write-dedup cache cleared, and the selected mode/system restore is applied automatically on reconnect.

## Layers

**`magsleep.core` (`blood/core`):**
- Paths/constants/config (`constants.blood`, `config.blood`), modes/status strings (`led_mode.blood`), protocol (`socket_protocol.blood`), framing and peer authorization (`socket_framing.blood`), pure command dispatch (`command_handler.blood`), socket server/client (`socket_server.blood`, `helper_connection.blood`), POSIX/IOKit FFI (`posix.blood`), MagSafe cable probe (`magsafe.blood`), AppleSMC (`smc.blood`), Mach-O hash (`macho_hash.blood`), helper version/lifecycle (`helper_lifecycle.blood`), sun schedule (`sun_schedule.blood`), bounded process (`bounded_process.blood`), daemon LED state (`daemon_led_state.blood`), agent signal state (`agent_signal.blood`), display power (`display_power_state.blood`), time (`time.blood`).
- Depends only on std + IOKit/CoreFoundation FFI, no AppKit or Sparkle.

**`magsleep.app` (`blood/app`):**
- AppKit menu bar app. Entry `main.blood`; Objective-C runtime classes registered before `NSApplication.run()` with vendored `objc.ClassBuilder` (`MagSleepAppDelegate`, `MagSleepTarget`, `NSScriptCommand` subclasses).
- State: Copy `AppContext` allocated with `PosixSys.malloc`, stored in each custom class's `_ctx` ivar; callbacks re-enter via `objc.with_receiver` + `ivar_get`. All ObjC calls use custom `@repr(transparent)` `ObjH` handles and `@objc` extern selectors. Nullable returns use `Option<ObjH>`. Mutable caches store owned fixed byte buffers rather than autoreleased ObjC strings.
- UI: `ui.blood` builds status item/menu; `actions.blood` handles tag-dispatched actions, startup prompts, alerts, Sparkle, and async operation completion; `agent_notifications.blood` provides the copy-instructions window and pasteboard action; `helper_manager.blood` wraps socket/privileged install/uninstall/status and app log; `applescript.blood` implements sdef commands using a pure status-details model; `ui_copy.blood` centralizes exact copy.
- Single-instance check uses `NSRunningApplication runningApplicationsWithBundleIdentifier:` comparing pid, activating existing and exiting.
- Sparkle: no link-time dependency; loads `Contents/Frameworks/Sparkle.framework` through `NSBundle`/`load`, creates `SPUStandardUpdaterController`; unavailable if missing/failed (`Check for Updates…` disabled with tooltip), with load failures appended to `~/Library/Logs/MagSleep/app.log`.

**`magsleep.helper` (`blood/helper`):**
- Root LaunchDaemon entry `magsleep.helper.main`: `--reset` writes system color and exits nonzero on failure; `--status` prints one read-only JSON object (`contentHash`, `mode`, `revision`, `magsafeConnected`); otherwise `run_daemon`.
- Startup: `ignore_sigpipe`, ensure `/Library/Preferences/MagSleep` 0755, load/heal config (writing only when a legacy config needs migration), seed sleeping and MagSafe cable/dormant state, signal watcher, CLOEXEC wake pipe with reassembling buffer, sun-worker request pipe, dispatch queue, `IORegisterForSystemPower` (failure degrades to display-poll/socket operation rather than aborting), display detector (1s poll of `CGDisplayIsAsleep` for all online displays; fallback to internal framebuffer brightness or `IODisplayWrangler`), initial `apply_mode()`, then socket server start immediately before the poll loop. Poll loop handles socket, signals, wake pipe, 1s display and MagSafe cable polls (display state also updates while Quit-suspended, without SMC writes), 3s reassert/rebind, and sun refresh at the next parsed sunrise/sunset (30m fallback, immediate on wake) via a blocked worker that wakes only on a pipe byte. Readiness probes require a `ping` response. Shutdown stops socket/SMC and restores LED system before joining the worker. Config save failure returns an error response without mutating in-memory state; malformed/unauthorized logs are rate-limited.
- Agent signal overlay: `agent:done`, `agent:needsInput`, and `agent:clear` update one runtime-only `AgentSignalState`; `done` blinks green for 5 s, `needs-input` blinks amber for up to 5 minutes or until cleared (0.5 s cadence), an unexpired waiting `needs-input` resumes after `done` expires, a new `needs-input` cancels `done`, and `clear` clears both. The overlay is suppressed while the system is asleep and resumes on wake; it remains active during display sleep, and Quit suspension ignores agent commands.
- Logging to stderr (launchd writes `/Library/Logs/MagSleep/helper.log`); printStatus marker kept as a live string literal for doctor symbol scan.

**`magsleep.agent` (`blood/agent`):**
- `magsleep-agent` CLI maps `done`, `needs-input`, and `clear` to authenticated helper socket commands; bundled at `MagSleep.app/Contents/Resources/magsleep-agent`.

**`magsleep.verify_key` (`blood/tools/verify-key`):**
- Reads `SPARKLE_EDDSA_KEY`, base64 decodes a 32-byte seed, derives Ed25519 public key with `std.crypto.ed25519_public`, compares base64 to `SUPublicEDKey` in Info.plist; prints guidance and exits 1 on error.

## Data Flows

**Mode request:** UI action/AppleScript → `send_command` → `HelperConnection.send` → socket JSON line → daemon `SocketServer` → peer auth → pure `handle_command` → persist config atomically 0644 → `applyMode` → persistent SMC write; response carries new config.

**Sleep/display/dormant:** IOKit callback writes 16-byte record to wake pipe; main loop dispatches to `DaemonLEDState`; display poll uses `CGDisplayIsAsleep` for all online displays (fallback: internal `IOMobileFramebuffer` brightness + `AppleClamshellState`); target color resolved (sleep mode + system/display asleep → off; nightSchedule + night → off, otherwise system; alwaysOff → off) with `.system` write dedup and `.off` re-assert. Cable poll reads `AppleHPMInterfaceType11` `ConnectionActive`; unplugged suppresses writes and reconnects apply the selected mode (or system restore while Quit-suspended). Quit suspends control and writes system until the app reopens.

**Helper update detection:** installed/bundled Mach-O content hashes primary, revision fallback (`HelperLifecycle`); mismatch triggers update prompt, status icon, and hidden `Update Helper…` item.

**Agent signal:** `magsleep-agent done|needs-input|clear` → helper socket command (`agent:done|needsInput|clear`) → `AgentSignalState` → blink overlay or restore selected mode; `needs-input` auto-clears after 5 minutes, `done` overlays for 5 s and resumes an unexpired waiting `needs-input`, and `clear` clears both.

**Install:** bundled `install-helper.sh` via `osascript do shell script … with administrator privileges` under a clean `env -i` environment; locks under `/var/run`, verifies bundle signature + helper cdhash + LaunchDaemon plist SHA-256, stages root-owned copies, verifies staged copies before touching the old job, re-signs at the final path, bootstraps with retries, rolls back on failure, writes `helper-version.txt`; the app runs this and the 15s reachability confirmation on a libdispatch worker and applies completion on the main queue.

**Uninstall:** bundled `uninstall-helper.sh` runs as root to unload/remove the helper and restore the LED; the app disables Launch at Login, then launches bundled `uninstall-cleanup.sh` detached as the user so it removes preferences, logs, caches, and the app bundle only after the app exits.

**AppleScript:** sdef cocoa classes resolved to registered `NSScriptCommand` subclasses; `get led status`/details perform live config/socket/hash reads; mode commands send socket requests; failures set error number -1700 and message.

## Security / Integrity

- Ad-hoc signing; bundle signature + helper cdhash pin + plist SHA-256 validated by installer; missing/malformed pins refuse build/install. Root-owned staging, final-path re-signing, and rollback reduce TOCTOU/partial-install failures.
- Fail-closed peer authorization at accept: uid 0 allowed, nil console allowed only for root, otherwise peer uid == console uid.
- Config writes atomic (`O_EXCL|O_NOFOLLOW` unique temp + `fsync` + rename) 0644; daemon heals corrupt/missing config with default; app preserves last known UI on unreadable config.
- Sparkle framework integrity pinned via `scripts/fetch-sparkle.sh` SHA-256; EdDSA key checked before signing appcast; sign script fails closed when key missing. Release gate verifies tag ancestry and sensitive-path equality with master; protected tags/master and tag rulesets remain required repository settings.

## Tests and Verification

- `blood test` (workspace): 87 tests — 62 in `blood/core` covering config, protocol, SMC layout, framing/auth, command handler, live socket server (responder-none daemon path, split write, oversized, idle sweep, restart/rebind, 32-client cap), client acks/errors/timeouts/oversized, bounded process/truncation/group cleanup, Mach-O thin/fat hash + lipo fixture, helper lifecycle, sun schedule/day-night freshness, daemon LED/dormant/agent-signal/display state; 15 in `blood/app` covering state/status (including dormant)/cancellation/AppleScript status record/async command job/menu image/menu ordering/removed items/dormant menu tooltip/header/agent window style/helper args/error detail/concurrent state merge; 8 in `blood/helper` covering status JSON/log limiting/rotation/wake buffering/config-persist failures/sun-fetch fallback/sun-worker EOF/display-sleep conversion; 1 in `blood/agent` for CLI command mapping; 1 in `blood/tools/verify-key` covering the RFC 8032 Ed25519 public-key vector.
- `blood check blood/core blood/helper blood/app blood/agent blood/tools/verify-key` (and root workspace) clean.
- `scripts/build-app.sh` reproducible payload verification (CI two clean builds), cdhash + plist pins, `bash -n`, YAML parse, `plutil -lint`, shellcheck workflow, `scripts/doctor.sh`.
- Manual privileged/UI smoke remains manual by design.
- App logging: helper operations, mode-request failures, Launch at Login changes, and Sparkle load/start failures append to `~/Library/Logs/MagSleep/app.log` (64 KiB tail cap). Helper logs rotate at 8 MiB to `/Library/Logs/MagSleep/helper.log.1` and reopen stderr/stdout to the new file.
