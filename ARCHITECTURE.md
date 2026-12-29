# Architecture

## Pattern Overview

Two-process daemon architecture written in Blood 0.0.25: an unprivileged AppKit menu bar app paired with a privileged root LaunchDaemon, communicating over a unix-domain socket with newline-delimited JSON, sharing `magsleep.core`.

Key characteristics:
- **Unprivileged app + privileged daemon split.** App never touches SMC; privileged install/uninstall run bundled shell scripts via `osascript` admin prompt. Mode/enable/disable/night-schedule are socket requests.
- **Shared core.** Protocol, config codec/store, pure state machines, SMC client, socket server/client, Mach-O hash, lifecycle rules and bounded process runner live in `blood/core` and are unit-tested.
- **Event-driven + bounded timers.** `IORegisterForSystemPower`, 1s internal framebuffer display poll (legacy fallback only if no internal framebuffer), 3s re-assert/socket self-heal, 30m sun schedule refresh via off-main worker.
- **One connection per request**; 4096-byte request cap; peer uid via `getpeereid` vs console uid, fail closed; client timeouts 1s connect / 2s response.
- **SMC writes require root**; daemon keeps one persistent `SMC.Connection` and writes `ACLC` only when needed (dedup system writes, always re-assert off); zero writes while Disabled.

## Layers

**`magsleep.core` (`blood/core`):**
- Paths/constants/config (`constants.blood`, `config.blood`), modes/status strings (`led_mode.blood`), protocol (`socket_protocol.blood`), framing (`socket_framing.blood`), pure command dispatch (`command_handler.blood`), peer auth (in `socket_server.blood` helpers), socket server/client (`socket_server.blood`, `helper_connection.blood`), POSIX FFI (`posix.blood`), AppleSMC (`smc.blood`), Mach-O hash (`macho_hash.blood`), helper version/lifecycle (`helper_lifecycle.blood`), sun schedule (`sun_schedule.blood`), bounded process (`bounded_process.blood`), daemon LED state (`daemon_led_state.blood`), display power (`display_power_state.blood`), time (`time.blood`).
- Depends only on std + IOKit/CoreFoundation FFI, no AppKit or Sparkle.

**`magsleep.app` (`blood/app`):**
- AppKit menu bar app. Entry `main.blood`; Objective-C runtime classes registered before `NSApplication.run()` with vendored `objc.ClassBuilder` (`MagSleepAppDelegate`, `MagSleepTarget`, `NSScriptCommand` subclasses).
- State: Copy `AppContext` allocated with `PosixSys.malloc`, stored in each custom class's `_ctx` ivar; callbacks re-enter via `objc.with_receiver` + `ivar_get`. All ObjC calls use custom `@repr(transparent)` `ObjH` handles and `@objc` extern selectors. Nullable returns use `Option<ObjH>`.
- UI: `ui.blood` builds status item/menu; `actions.blood` handles tag-dispatched actions, startup prompts, onboarding alert, alerts, Sparkle; `helper_manager.blood` wraps socket/privileged install/uninstall/status; `applescript.blood` implements sdef commands using live config/socket/hash queries; `ui_copy.blood` centralizes exact copy.
- Single-instance check uses `NSRunningApplication runningApplicationsWithBundleIdentifier:` comparing pid, activating existing and exiting.
- Sparkle: no link-time dependency; loads `Contents/Frameworks/Sparkle.framework` through `NSBundle`/`load`, creates `SPUStandardUpdaterController`; unavailable if missing/failed (`Check for Updates…` disabled with tooltip).

**`magsleep.helper` (`blood/helper`):**
- Root LaunchDaemon entry `magsleep.helper.main`: `--reset` writes system color; `--status` prints one read-only JSON object (`contentHash`, `enabled`, `mode`, `nightScheduleEnabled`, `revision`); otherwise `run_daemon`.
- Startup: `ignore_sigpipe`, ensure `/Library/Preferences/MagSleep` 0755, load/heal config, seed sleeping state from live power + sleepimage mtime, signal watcher, socket server, wake pipe, dispatch queue, `IORegisterForSystemPower`, display detector (1s poll if internal framebuffer brightness present, else `IODisplayWrangler` interest notification). Poll loop handles socket, signals, wake pipe, display poll, 3s reassert/rebind, 30m sun worker via shared slot. Shutdown restores LED system and closes SMC/socket/fds.
- Logging to stderr; printStatus marker kept as a live string literal for doctor symbol scan.

**`magsleep.verify_key` (`blood/tools/verify-key`):**
- Reads `SPARKLE_EDDSA_KEY`, base64 decodes a 32-byte seed, derives Ed25519 public key with `std.crypto.ed25519_public`, compares base64 to `SUPublicEDKey` in Info.plist; prints guidance and exits 1 on error.

## Data Flows

**Mode request:** UI action/AppleScript → `send_command` → `HelperConnection.send` → socket JSON line → daemon `SocketServer` → peer auth → pure `handle_command` → persist config atomically 0644 → `applyMode` → persistent SMC write; response carries new config.

**Sleep/display:** IOKit callback writes 16-byte record to wake pipe; main loop dispatches to `DaemonLEDState`; display poll decodes internal `IOMobileFramebuffer` brightness + `AppleClamshellState`; target color resolved (disabled → system; night schedule + night → off; sleep mode + system/display asleep → off; alwaysOff → off) with `.system` write dedup and `.off` re-assert.

**Helper update detection:** installed/bundled Mach-O content hashes primary, revision fallback (`HelperLifecycle`); mismatch triggers update prompt, status icon, and hidden `Update Helper…` item.

**Install:** bundled `install-helper.sh` via `osascript do shell script … with administrator privileges`; verifies signature + cdhash pin, lockf, bootout/install/resign/validate/bootstrap, writes `helper-version.txt`; app confirms socket reachability up to 15s.

**AppleScript:** sdef cocoa classes resolved to registered `NSScriptCommand` subclasses; `get led status`/details perform live config/socket/hash reads; mode commands send socket requests; failures set error number -1700 and message.

## Security / Integrity

- Ad-hoc signing; bundle signature + helper cdhash pin validated by installer; missing/malformed pin refuses build/install.
- Fail-closed peer authorization: uid 0 allowed, nil console allowed only for root, otherwise peer uid == console uid.
- Config writes atomic (temp + rename) 0644; daemon heals corrupt/missing config with default.
- Sparkle framework integrity pinned via `scripts/fetch-sparkle.sh` SHA-256; EdDSA key checked by Blood verifier before signing appcast.

## Tests and Verification

- `blood test` (workspace): 46 tests — 41 in `blood/core` covering config, protocol, SMC layout, framing, auth, command handler, live socket server (one request, split write, oversized, idle sweep, restart/rebind, 32-client cap), client acks/errors/timeouts/oversized, bounded process, Mach-O thin/fat hash + lipo fixture, helper lifecycle, sun schedule/day-night, daemon LED/display state; 5 in `blood/app` covering menu item image visibility, menu wiring, helper install argument ordering, percent-encoding and installer error detail.
- `blood check blood/core blood/helper blood/app blood/tools/verify-key` (and root workspace) clean.
- `scripts/build-app.sh` reproducible payload verification (CI two clean builds), cdhash pin, `bash -n`, YAML parse, `plutil -lint`, `scripts/doctor.sh`.
- Manual privileged/UI smoke remains manual by design.
