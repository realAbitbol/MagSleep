# Agent guidance

## Workflow rules

- **Never commit, push, tag, or run `make release` unless the user explicitly approves.** Make changes in the working tree, report what changed and how it was verified, and wait for approval before any git write operation.
- **Never add user-visible items (menu items, UI, alerts) that serve debugging/development purposes without asking first** — the menu is user-facing polish only.

## Project

macOS menu bar app (AppKit) that turns off the MagSafe LED on sleep, restores on wake, and can keep it off. Apple Silicon (arm64) only, macOS 15.0+, written in **Blood 0.0.25** (Clang 16+ required). The app loads Sparkle 2.10.0 at runtime from the bundled framework; no Swift sources or SwiftPM remain.

## Structure

- `workspace.blood` — Blood workspace (`magsleep.core`, `magsleep.helper`, `magsleep.app`, `magsleep.verify_key`, vendored `objc`)
- `blood/core/` — `magsleep.core` shared library: constants/config codec/store, socket protocol/framing/peer auth/server/client, AppleSMC client, Mach-O content hash, helper lifecycle, sun schedule/day/night, bounded subprocess runner, daemon LED/display state machines, POSIX/IOKit FFI. Tests are sibling `*_tests.blood` files (41 tests).
- `blood/helper/` — `magsleep.helper` privileged LaunchDaemon (`magsleep.helper.main`): IOKit/CoreFoundation power/display FFI, event loop, socket server integration, `--reset`/`--status`, config persistence, SMC writes, night schedule worker, SIGPIPE ignored.
- `blood/app/` — `magsleep.app` menu bar app: `main.blood` entry/class registration/callbacks, `objc_support.blood` Objective-C/AppKit/Foundation/ServiceManagement/Sparkle selectors, `state.blood` AppContext + refresh/menu state, `ui.blood` menu/status item construction, `actions.blood` menu actions/startup/onboarding/alerts/Sparkle, `helper_manager.blood` socket/privileged script flows, `applescript.blood` NSScriptCommand handlers, `ui_copy.blood` exact UI strings. Tests are sibling `*_tests.blood` files (5 tests: menu image/visibility, menu wiring, helper install args, percent-encoding, installer error detail).
- `blood/tools/verify-key/` — `magsleep.verify_key` Sparkle EdDSA key verifier.
- `blood/third_party/objc/` — vendored `pkg/objc` 0.0.25 helpers (handles, ClassBuilder, libdispatch main queue, try/weak) so workspace checks are clean and class registration remains available.
- `packaging/` — Info.plist template (version/build substituted), LaunchDaemon plist, AppleScript sdef, static `AppIcon.icns`.
- `scripts/` — `build-app.sh` (Blood builds + Sparkle fetch + bundle/cdhash/provenance), `fetch-sparkle.sh` (pinned 2.10.0 + SHA-256), `sign-appcast.sh`, `install-helper.sh`, `uninstall-helper.sh`, `doctor.sh`, release/signing/scanning scripts, git hook.
- `Documentation/adr/` — ADRs (`0001-ad-hoc-signing.md`, `0002-private-apis-and-display-detection.md`).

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

Build/test a package directly: `blood check blood/core`, `blood check blood/helper`, `blood check blood/app`, `blood test blood/core`, `blood build magsleep.app.main --target macos-arm64 -o /tmp/magsleep-app`.

`scripts/build-app.sh` builds `magsleep.app.main` and `magsleep.helper.main` with `blood`, fetches `.build/sparkle/` via `scripts/fetch-sparkle.sh`, copies the static `packaging/AppIcon.icns`, helper scripts, sdef, LaunchDaemon plist, and Sparkle.framework, embeds `helper-revision.txt`/`helper-cdhash.txt`/`build-info.json`, derives a deterministic 14-digit UTC-seconds `CFBundleVersion`, marks dirty tracked trees with `<sha>-dirty`, and ad-hoc signs. The helper cdhash pin is required and validates.

The app must run from the built `.app` bundle (resources are bundled at build time).

## Architecture

Two processes, IPC over a unix-domain socket:

```
MagSleep.app (user)
  ├─ AppleScript "do shell script … with administrator privileges" → install-helper.sh / uninstall-helper.sh
  └─ HelperConnection (magsleep.core) → /var/run/magsleep.sock (JSON line request/ack)
magsleep-helper (root LaunchDaemon)
  ├─ SocketServer (core) → /var/run/magsleep.sock, one connection/request, peer uid via getpeereid vs console uid (fail closed), 4096-byte cap
  ├─ event-driven: IORegisterForSystemPower + 1s display poll of internal IOMobileFramebuffer brightness + legacy IODisplayWrangler fallback + 3s re-assert + 30m sun schedule
  └─ persistent SMC.Connection writing ACLC (0 system, 1 off, 3 green, 4 amber); zero SMC traffic while Disabled
```

- **Config**: `/Library/Preferences/MagSleep/config.plist` (root-owned, 0644, daemon-written; app reads). Fields `mode` (`sleep` default / `alwaysOff`), `enabled`, `nightScheduleEnabled`. Missing/corrupt config falls back to default; daemon heals on startup.
- **Helper lifecycle**: `install-helper.sh` verifies bundle signature + cdhash pin, serializes with `lockf`, bootouts old job, installs binary/plist, strips xattrs, re-signs, validates, bootstraps with retries, writes `helper-version.txt` on success. App compares Mach-O content hashes first (`MachOContentHash`), revision fallback. `--reset` restores system LED; `--status` prints one read-only JSON object (`contentHash`, `enabled`, `mode`, `nightScheduleEnabled`, `revision`). `printStatus` string marker remains in helper for doctor detection.
- **App UI**: AppKit runtime classes registered before `NSApplication.run()` via vendored `pkg/objc` ClassBuilder (`MagSleepAppDelegate`, `MagSleepTarget`, five NSScriptCommand subclasses). AppContext is a Copy struct allocated with `PosixSys.malloc` and stored in each custom class's `_ctx` ivar; callbacks re-enter it via `objc.with_receiver` + `ivar_get`. All selectors use custom `@repr(transparent)` ObjH handles with `@objc` extern services. Menu status items mirror the approved menu titles/tooltips/icons/tags; actions dispatch by NSMenuItem tag. Alerts match the UI copy constants in `ui_copy.blood`. AppleScript handlers compute live status directly from config/socket/Mach-O hashes.
- **Sparkle**: no link-time dependency; app loads `Contents/Frameworks/Sparkle.framework` via `NSBundle bundleWithPath:`/`load` and creates `SPUStandardUpdaterController`; unavailable if load/class/controller fails (`Check for Updates…` disabled with tooltip).
- **Display-off detection**: 1s poll of internal framebuffer brightness; `AppleClamshellState` guard makes clamshell-with-external-display unknown (documented limitation); legacy fallback only if no internal framebuffer at startup.
- **Diagnostics**: `make doctor` runs `scripts/doctor.sh` (read-only); helper `--status` + content hash comparison + capability mismatch detection.

## Tests

- `blood test` (workspace): 46 tests total — `blood/core` 41 tests across config/protocol/SMC layout/socket framing/peer auth/command handler/socket server live integration/helper connection/helper lifecycle/Mach-O hashing (thin + fat32/fat64 + lipo fixture)/bounded process/time/sun schedule/day-night/daemon LED state/display power; `blood/app` 5 tests covering menu item image visibility, status menu wiring, helper install argument ordering, percent-encoding and installer error detail.
- App: `blood check blood/app` + build; API smoke via AppleScript (`get led status`, `get led status details`).
- Helper: build + `--status` JSON/read-only verification + `strings` printStatus marker.
- `make doctor` and `bash -n`/YAML validation cover scripts and CI.

## Notes

- Never add Swift, SwiftLint, Lethen or SwiftPM dependencies; Blood 0.0.25 + vendored objc only.
- Blood has no `import`; use fully qualified `magsleep.core.*` / `objc.*` names and declare dependencies in `package.blood`.
- `@objc` nullable object returns must be `Option<ObjH>`; passing a null handle where AppKit expects nil traps, so pass non-null objects or use Option parameters.
- `serve`/privileged operations during verification are manual only; do not auto-install or modify the installed helper without user approval.
