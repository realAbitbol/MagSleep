# Agent guidance

## Workflow rules

- **Never commit, push, tag, or run `make release` unless the user explicitly approves.** Make changes in the working tree, report what changed and how it was verified, and wait for approval before any git write operation.
- **Never add user-visible items (menu items, UI, alerts) that serve debugging/development purposes without asking first** — the menu is user-facing polish only.

## Project

macOS menu bar app (AppKit) that turns off the MagSafe LED on sleep, restores on wake, and can keep it off. It enters a dormant state when the MagSafe cable is unplugged and resumes the selected mode on reconnect. Apple Silicon (arm64) only, macOS 15.0+, written in **Blood 0.0.30** (Apple Clang 17+ required). The app loads Sparkle 2.10.0 at runtime from the bundled framework; no Swift sources or SwiftPM remain.

## Structure

- `workspace.blood` — Blood workspace (`magsleep.core`, `magsleep.helper`, `magsleep.app`, `magsleep.agent`, `magsleep.verify_key`, vendored `objc`)
- `blood/core/` — `magsleep.core` shared library: constants/config codec/store, socket protocol/framing/peer auth/server/client, AppleSMC client, MagSafe cable presence probe, Mach-O content hash, helper lifecycle, sun schedule/day/night, bounded subprocess runner, daemon LED/display state machines, agent signal state machine, POSIX/IOKit FFI. Tests are sibling `*_tests.blood` files (62 tests).
- `blood/helper/` — `magsleep.helper` privileged LaunchDaemon (`magsleep.helper.main`): IOKit/CoreFoundation/CoreGraphics power/display FFI, event loop, socket server integration, `--reset`/`--status`, config persistence, SMC writes, MagSafe cable poll/dormant handling, night schedule worker, SIGPIPE ignored, rate-limited logs, 8 MiB self-rotation. Tests are sibling `*_tests.blood` files (8 tests).
- `blood/app/` — `magsleep.app` menu bar app: `main.blood` entry/class registration/callbacks/background dispatch, `objc_support.blood` Objective-C/AppKit/Foundation/ServiceManagement/Sparkle/pasteboard selectors, `state.blood` AppContext + refresh/menu state, `ui.blood` menu/status item construction, `actions.blood` menu actions/startup/alerts/Sparkle, `agent_notifications.blood` copy-paste agent instructions window and clipboard action, `helper_manager.blood` socket/privileged script flows and app log, `applescript.blood` NSScriptCommand handlers and status model, `ui_copy.blood` exact UI strings and named menu tags. Tests are sibling `*_tests.blood` files (15 tests: state/status/cancellation/AppleScript record/menu image and ordering/removed items/agent window style/visibility/helper args/error detail/state merge/SMAppService nullable-pointer regression).
- `blood/agent/` — `magsleep.agent` (`magsleep-agent`) CLI: maps `done`, `needs-input`, `clear` to authenticated helper socket commands. Tests: 1.
- `blood/tools/verify-key/` — `magsleep.verify_key` Sparkle EdDSA key verifier.
- `blood/third_party/objc/` — vendored `pkg/objc` 0.0.25 helpers (handles, ClassBuilder, libdispatch main queue, try/weak) so workspace checks are clean and class registration remains available.
- `packaging/` — Info.plist template (version/build substituted), LaunchDaemon plist, AppleScript sdef, static `AppIcon.icns`.
- `scripts/` — `build-app.sh` (Blood builds + Sparkle fetch + bundle/cdhash/provenance), `fetch-sparkle.sh` (pinned 2.10.0 + SHA-256), `sign-appcast.sh`, `install-helper.sh`, `uninstall-helper.sh`, `uninstall-cleanup.sh`, `doctor.sh`, release/signing/scanning scripts, git hook.
- `Documentation/` — user guides (`INSTALL.md`, `USAGE.md`, `AGENT_SIGNALS.md`, `AUTOMATION.md`, `DEVELOPMENT.md`, `RELEASING.md`), the menu screenshot, and `adr/` (`0001-ad-hoc-signing.md`, `0002-private-apis-and-display-detection.md`).

## Build & Run

All commands are Makefile targets (Blood must be on PATH at `$HOME/.blood/bin`):

|Command|Description|
|---|---|
|`make app`|Build `dist/MagSleep.app` (Blood release, arm64)|
|`make run`|Open `dist/MagSleep.app`, building it only if missing|
|`make install`|Copy `dist/MagSleep.app` to `/Applications` (replaces app)|
|`make dmg VERSION=X.Y.Z`|Create distributable DMG|
|`make test`|`blood test`|
|`make lint`|`blood check` + `blood lint`|
|`make doctor`|Read-only local diagnostic (`scripts/doctor.sh`), exit 1 only on FAIL|
|`make release VERSION=X.Y.Z`|**CI-only release driver** (no local build)|
|`make clean`|Remove `.build` and `dist`|

Build/test a package directly: `blood check blood/core`, `blood check blood/helper`, `blood check blood/app`, `blood test blood/core`, `blood build magsleep.app.main --target macos-arm64 --release --opt=z --lto=full -o /tmp/magsleep-app`.

`scripts/build-app.sh` builds `magsleep.app.main`, `magsleep.helper.main`, and `magsleep.agent.main` with `--release --opt=z --lto=full`, fetches `.build/sparkle/` via `scripts/fetch-sparkle.sh`, copies the static `packaging/AppIcon.icns`, helper scripts, sdef, LaunchDaemon plist, `agent_notifications.txt`, and Sparkle.framework, embeds `helper-revision.txt`/`helper-cdhash.txt`/`helper-plist-sha256.txt`/`build-info.json`, derives a deterministic 14-digit UTC-seconds `CFBundleVersion`, marks dirty tracked/untracked trees with `<sha>-dirty`, and ad-hoc signs. The helper cdhash and LaunchDaemon plist SHA-256 pins are required and validated.

The app must run from the built `.app` bundle (resources are bundled at build time).

## Architecture

Two processes, IPC over a unix-domain socket:

```
MagSleep.app (user)
  ├─ AppleScript "do shell script … with administrator privileges" → install-helper.sh / uninstall-helper.sh
  └─ HelperConnection (magsleep.core) → /var/run/magsleep.sock (JSON line request/ack)
magsleep-helper (root LaunchDaemon)
  ├─ SocketServer (core) → /var/run/magsleep.sock, one connection/request, peer uid via getpeereid vs console uid (fail closed), 4096-byte cap
  ├─ event-driven: IORegisterForSystemPower + 1s poll of CGDisplayIsAsleep for all online displays (IOMobileFramebuffer brightness / IODisplayWrangler legacy fallback) + 3s re-assert + sun schedule refresh at the next parsed sunrise/sunset (30m fallback, immediate refresh on wake) through a blocking pipe-driven worker; 1s MagSafe cable poll enters a dormant state with no LED writes and resumes the selected mode on reconnect
  └─ persistent SMC.Connection writing ACLC (0 system, 1 off, 3 green, 4 amber); no periodic SMC writes while suspended by Quit, retries a failed restore-to-system
```

- **Config**: `/Library/Preferences/MagSleep/config.plist` (root-owned, 0644, daemon-written; app reads). Single field `mode` (`sleep`, `nightSchedule`, `alwaysOff`). Legacy configs with `enabled=false`/`nightScheduleEnabled` migrate on decode (`disabled` → Sleep; night schedule → exclusive NightSchedule) and are rewritten only when a migration changes the schema. Missing/corrupt config falls back to default on daemon startup; the app preserves its last known UI state until a valid read. Config writes use unique `O_EXCL|O_NOFOLLOW` temp files, `fsync`, and atomic rename.
- **Helper lifecycle**: `install-helper.sh` runs under a clean environment, serializes with the `/var/run/magsleep-install.lock` directory lock, verifies bundle signature + helper cdhash + LaunchDaemon plist SHA-256, stages root-owned copies, verifies staged copies before disturbing the old job, re-signs at the final path, bootstraps with retries, and rolls back to the prior helper/plist on failure; writes `helper-version.txt` on success. The plist carries no `RLIMIT_FSIZE`; malformed/unauthorized socket requests are rate-limited. App compares Mach-O content hashes first (`MachOContentHash`), revision fallback. `--reset` restores system LED and exits nonzero if the SMC write fails; `--status` prints one read-only JSON object (`contentHash`, `mode`, `revision`, `magsafeConnected`). `printStatus` string marker remains in helper for doctor detection.
- **App UI**: AppKit runtime classes registered before `NSApplication.run()` via vendored `pkg/objc` ClassBuilder (`MagSleepAppDelegate`, `MagSleepTarget`, four NSScriptCommand subclasses). AppContext is a Copy struct allocated with `PosixSys.malloc` and stored in each custom class's `_ctx` ivar; callbacks re-enter it via `objc.with_receiver` + `ivar_get`. All selectors use custom `@repr(transparent)` ObjH handles with `@objc` extern services. Menu status items mirror the approved menu titles/tooltips/icons/tags; actions dispatch by NSMenuItem tag. Alerts match the UI copy constants in `ui_copy.blood`. Privileged install/uninstall and connection confirmation run on a libdispatch worker and complete on the main queue. AppleScript handlers compute live status directly from config/socket/Mach-O hashes.
- **Sparkle**: no link-time dependency; app loads `Contents/Frameworks/Sparkle.framework` via `NSBundle bundleWithPath:`/`load` and creates `SPUStandardUpdaterController`; unavailable if load/class/controller fails (`Check for Updates…` disabled with tooltip), with failures appended to `~/Library/Logs/MagSleep/app.log`.
- **Display-off detection**: 1s poll of `CGDisplayIsAsleep` across all online displays (verified in a root LaunchDaemon, including clamshell with external-only displays); fallback to internal `IOMobileFramebuffer` brightness with an `AppleClamshellState` guard, then `IODisplayWrangler` legacy notifications if `CGDisplayIsAsleep` is unavailable. MagSafe cable presence is read from `AppleHPMInterfaceType11` `ConnectionActive`; unplugged (or launched unplugged) suppresses SMC writes, shows `cable.connector.horizontal` / **Dormant — MagSafe unplugged**, and writes the selected target again on reconnect.
- **Diagnostics**: `make doctor` runs `scripts/doctor.sh` (read-only); helper `--status` + content hash comparison + capability mismatch detection.

## Tests

- `blood test` (workspace): 87 tests total — `blood/core` 62 tests across config/protocol/SMC layout/socket framing/peer auth/command handler/socket server live integration/helper connection/helper lifecycle/Mach-O hashing (thin + fat32/fat64 + lipo fixture)/bounded process including process-group timeout cleanup/time/sun schedule/day-night/daemon LED/dormant state/agent signal including sleep overlay/display power; `blood/app` 15 tests covering state/status precedence (including dormant), cancellation, AppleScript status records, menu item image visibility, menu ordering/removed items, dormant menu tooltip/header, agent window style/visibility, helper install argument ordering, installer error detail, and concurrent state merge; `blood/helper` 8 tests covering status JSON, log limiting/rotation, wake buffering, config-persist failures, sun-fetch fallback, sun-worker EOF exit, and display-sleep conversion; `blood/agent` 1 test for CLI command mapping; `blood/tools/verify-key` 1 RFC 8032 key-derivation vector.
- App: `blood check blood/app` + build; API smoke via AppleScript (`get led status`, `get led status details`).
- Helper: build + `--status` JSON/read-only verification + `strings` printStatus marker.
- `make doctor` and `bash -n`/YAML validation cover scripts and CI.

## Notes

- Never add Swift, SwiftLint, Lethen or SwiftPM dependencies; Blood 0.0.30 + vendored objc only.
- Blood has no `import`; use fully qualified `magsleep.core.*` / `objc.*` names and declare dependencies in `package.blood`.
- `@objc` nullable object returns must be `Option<ObjH>`; passing a null handle where AppKit expects nil traps, so pass non-null objects or use Option parameters.
- `serve`/privileged operations during verification are manual only; do not auto-install or modify the installed helper without user approval.
- Release secrets require repository settings: `v*` tags and `master` are covered by rulesets against deletion/force-push; secret-bearing jobs (`scan`, `sign`, `repair-sign`) use the `release` environment with required reviewer `realAbitbol`; do not bypass the workflow's tag-trust gate. The gate verifies tag ancestry and sensitive path equality with `master`.
- The app performs a read-only AppleSMC capability probe at launch; all SMC writes remain in the helper. Privileged install/uninstall, connection confirmation, periodic refresh/probe/hash, menu commands, and AppleScript status/details run off-main; AppKit updates and AppleScript resume happen on the main thread.
