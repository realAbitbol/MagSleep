# Changelog

All notable changes to MagSleep are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/), and
this project adheres to [Semantic Versioning](https://semver.org/).

`make release VERSION=x.y.z` extracts this file's `[x.y.z]` section and uses
it for the GitHub release body and the in-app Sparkle update notes.

## [1.5.8] - 2027-01-02

### Changed

- Upgraded the pinned Blood toolchain from 0.0.29 to 0.0.30 (requires Apple Clang 17+ on arm64).
- Updated the Blood 0.0.30 CI install pins, build script/check, and documentation requirements.
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/de47381b5bf17ba6a2fd85a6fea929c83f7e26fb1d70057670c8879422a4b178/detection)

## [1.5.7] - 2027-01-01

### Changed

- Upgraded the pinned Blood toolchain from 0.0.28 to 0.0.29.
- Migrated package FFI link manifests to 0.0.29 `Ffi.links` syntax.
- Replaced boolean-flag helper APIs with small state structs and removed unnecessary `Copy` derives from large FFI structs.
- Reduced optimized build sizes to ~283 KB (app), ~332 KB (helper), and ~4.5 MB (bundle).
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/9e6986f9156c3d17fa1b4232d25bfdddb6e40b2b1e0a6b1619fe2214118386da/detection)

## [1.5.6] - 2026-12-31

### Changed

- Removed the first-run onboarding window. A fresh launch defaults to **Sleep Mode** and prompts once to install the helper; cancelling the install or helper update quits MagSleep.
- Release CI now runs `scan` and `repair-tools` on `ubuntu-latest`, while macOS jobs use `macos-latest`; `fetch-sparkle.sh` and `virustotal-scan.sh` are portable to Linux.
- VirusTotal polling now has a 300-second wall-clock deadline and bounded retries so a slow scan cannot block publishing indefinitely.
- Release builds now use `macos-latest` instead of `xcode-27`.
- Uninstall now removes `/Applications/MagSleep.app`, the root-owned `/var/run/magsleep-install.lock`, and user preferences, caches, logs, HTTP storage, and saved state after the app exits; the app no longer attempts preferences cleanup before termination.
- Uninstall cleanup runs from the bundled user-level cleanup script after the app returns, and Launch at Login is disabled before cleanup.
- Helper install/uninstall locking now uses an atomic directory lock with stale-lock recovery.
- Release CI now runs `blood check`/`blood lint`, and the release gate includes `blood/tools/verify-key` in sensitive-path checks.

### Fixed

- Fixed Linux `scan` checksum calculation by using `sha256sum` with a `shasum` fallback.
- Fixed release workflow reliability after the `v1.5.5` scan job lost runner communication.
- Uninstall cleanup now deletes `com.magsleep.MagSleep` defaults as the logged-in user and handles a trailing slash in the resources path.
- Refused admin authorization during install or update now exits cleanly instead of leaving a half-configured app running.
- Removed dead app/core helpers, unused ObjC selectors, no-op branches, and obsolete onboarding state after the onboarding removal.
- Removed obsolete SwiftPM Dependabot configuration and refreshed structure and ADR documentation.
- Updated documentation for the onboarding removal, uninstall cleanup, and current test counts.
- VirusTotal scan of the DMG: [submitted — results pending](https://www.virustotal.com/gui/file/7959f773125d5fdf300e855017a81baf0d333f3201bbd8cb753b4f64ffc40215/detection)

## [1.5.3] - 2026-12-31

### Fixed

- Menu bar icon left-click reliability on macOS 27: the status item now uses button target/action with mouse-up handling and presents its menu explicitly instead of relying on `NSStatusItem.menu`.
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/6c29164f0b974a24ae61e4e1ad07fc0f097bb50b76758131b2f431521efe44d8/detection)

## [1.5.2] - 2026-12-31

### Fixed

- Avoid boot-time "The MagSleep helper did not respond in time" alerts: the helper now starts its socket only after initialization and readiness probes require a `ping` response.
- Increased the response timeout to 4 seconds and added bounded retries for transient helper response timeouts.

## [1.5.1] - 2026-12-31

### Changed

- Display sleep detection now polls `CGDisplayIsAsleep` for all online displays, adding external-display and clamshell detection; internal framebuffer brightness and legacy `IODisplayWrangler` paths remain as fallbacks.
- Sun schedule refresh now runs at the next parsed sunrise/sunset with a 30-minute fallback; the off-main worker blocks on a request pipe instead of polling every second.
- Disabled the idle agent-signal timer when no signal is active, removing redundant once-per-second `.Off` SMC writes.
- Removed the unused helper `Clock` capability.

### Fixed

- Sun worker now exits cleanly on request-pipe EOF during daemon shutdown.
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/79ff546d0babd2ade2f081b6bc9cee18e1291eb1d6afc2ec0f8d64793decb548/detection)

## [1.5.0] - 2026-12-30

### Added

- **Agent notifications**: AI agents can signal through the MagSafe LED with `magsleep-agent needs-input` (amber blink, auto-clears after 5 minutes or on `clear`), `done` (green blink for 5 seconds), and `clear`. An unexpired waiting `needs-input` resumes after a `done` overlay expires; a new `needs-input` cancels `done`; `clear` clears both. Signals override the active mode while present and are ignored when MagSleep is suspended by Quit.
- **Set agent notifications** menu item: opens a small window with a copy-paste instruction prompt and a **Copy** button; clicking Copy places the instructions on the pasteboard and closes the window.
- `agent_notifications.txt` and `Documentation/AGENT_SIGNALS.md` with the universal CLI contract and researched, concrete setup for omp, OpenCode, Hermes, Claude Code, Codex, Cursor, GitHub Copilot CLI, Gemini CLI, Windsurf, Cline, Roo, Continue, Zed, and Aider. `build-app.sh` bundles `magsleep-agent` and `agent_notifications.txt` inside MagSleep.app.

### Changed

- Build app, helper, and tool binaries with `--release --opt=z --lto=full` locally and in CI, reducing the app binary to ~423 KB and helper to ~372 KB while preserving short build times.
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/50b24e6304618bb5c162f4ad81c08ef7b9c0df9fc0204608d22745e66e6dc878/detection)

## [1.4.11] - 2026-12-30

### Changed

- Changed the dormant menu-bar status icon to `cable.connector.horizontal`.
- The app timer now runs in common run-loop modes and updates the menu while it is open, so plugging or unplugging MagSafe updates the status icon and menu immediately.

## [1.4.10] - 2026-12-30

### Added

- **Dormant state when the MagSafe cable is unplugged**: the helper polls the `AppleHPMInterfaceType11` `ConnectionActive` property, suppresses SMC writes while disconnected, clears write deduplication, and resumes the selected mode (or Quit restore) when the cable reconnects. The menu bar shows `cable.connector.slash` and **Dormant — MagSafe unplugged**, mode items explain that the selected mode applies on reconnect, and `get led status` reports `dormant (MagSafe unplugged)`.
- Updated README memory figures to measured values (4.9 MB bundle, 78–79 MB RSS / ~31 MB physical footprint) and the current helper size (~588 KB).

### Fixed

- **Main-thread and state safety**: merged callback state writes so background completions made during modal alerts are preserved; AppleScript mode commands and onboarding completion now run off the main thread; timed-out bounded processes kill their process group; daemon shutdown deregisters IOKit power/display notifications; external helper replacement is detected by file fingerprint and re-hashed.
- **Resilience and recovery**: retained the last good sun schedule across wake and failed refreshes; prevented stale-sleep healing during pending sleep; refreshed cable/display state on wake; preserved dormant state across transient IOKit failures and failed open after bounded unknown state; avoided redundant config writes when re-sending the same mode; bounded sun-fetch timeout; reduced idle polling wakeups; fixed legacy display fallback polling; exposed `magsafeConnected` in helper `--status`; made `--reset` and uninstall fail when LED restoration fails.
- **App reliability**: preserved the previous cable state on unknown probes, restored helper activation in the recovery path, fixed initial menu enablement, guarded install/uninstall/launch actions while busy, released onboarding handles on success, shortened quit suspend timeout, disabled sudden termination, and skipped helper hashing for status-text queries.
- **Build/release hardening**: install rollback is armed only after the old job unloads; Sparkle signing uses fixed root paths and XML-validated signatures; Sparkle cache verifies its recorded SHA-256 and signature; build provenance includes untracked files; shell/plist syntax checks run in the pre-commit hook; pre-commit cleanup; README split into focused documentation files.

## [1.4.9] - 2026-12-30

### Changed

- Updated the pinned Blood toolchain from 0.0.26 to 0.0.28 and rebuilt the app and helper with it. `blood rewrite --to 0.0.28 --from 0.0.26 --apply` reported zero source changes; the removed or changed 0.0.27–0.0.28 APIs are unused by MagSleep.
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/0bc2f1e6b3976779a880714fa29e83909f176110fb94913f365756364eca8fa9/detection)

## [1.4.8] - 2026-12-29

### Changed

- Use the distinct `sunset` SF Symbol for Night Schedule in the menu and menu bar, instead of the similar `moon.stars` icon used by Sleep Mode.
- VirusTotal scan of the DMG: [0 malicious / 74 engines](https://www.virustotal.com/gui/file/c1d60ef8153f27ee3afe38056140e64d6865dcf177b31ad1dcf6ffa718d2242c/detection)

## [1.4.7] - 2026-12-29

### Changed

- Reorganized the menu bar menu: Sleep Mode, Night Schedule, Always Off are grouped as exclusive modes; removed Disabled and Report a Problem; moved Buy me a coffee above About MagSleep; removed separators after Launch at Login and before Uninstall MagSleep; replaced numeric menu tags with named constants.
- **Night Schedule is now an exclusive mode** (`mode=nightSchedule`): LED off from sunset to sunrise and macOS control during the day. Legacy `nightScheduleEnabled=true` configs migrate to it.
- **Disabled removed** from the menu, daemon commands, AppleScript API, `--status` JSON, and docs; legacy `enabled=false` configs migrate to Sleep Mode. Quitting MagSleep now sends a suspend request that restores the LED to macOS; reopening the app resumes the configured mode.
- Mode menu items are disabled with explanatory tooltips when the helper is missing, not running, or needs an update.
- Updated the Blood toolchain pin and build/release checks from 0.0.25 to 0.0.26; `blood rewrite --to 0.0.26 --from 0.0.25 --apply` reported zero source rewrites needed.

### Fixed

- When MagSleep is suspended by Quit, the helper retries restoring the LED to macOS if the initial SMC write fails, then stops writing once restored.
- VirusTotal scan of the DMG: [1 malicious / 74 engines](https://www.virustotal.com/gui/file/022c95fe95b8c359989cdd13361eec823b3a963efe42841e9ef69f214184459b/detection)

## [1.4.6] - 2026-12-29

### Fixed

- **VirusTotal submission IDs**: `virustotal-scan.sh` now accepts opaque printable UTF-8 analysis IDs up to 1024 bytes and percent-encodes them for polling, instead of rejecting anything outside the old base64-only regex. Failure reasons now include `error.code` or the received ID length so API/network failures remain diagnosable without leaking response content.
- VirusTotal scan of the DMG: [0 malicious / 74 engines](https://www.virustotal.com/gui/file/76598988611ba88008df694351cd2a6b7a8fca733dd8f8945e767160c33f6170/detection)

## [1.4.5] - 2026-12-29

### Fixed

- **Blood test cache enabled**: removed the unused `-Wl,-rpath,@executable_path/../Frameworks` linker flag from the app and helper package manifests; Sparkle is loaded at runtime via `NSBundle`, neither binary links it, and Blood's test-cache validator had rejected the `@executable_path` path, disabling the test verdict cache.
- VirusTotal scan of the DMG: [scan failed](https://www.virustotal.com/gui/file/f640be5073e02728b3b32d9c57b93d1d816d6293971d444b673db5dee9260cab/detection)

## [1.4.4] - 2026-12-29

### Fixed

- **App memory safety and state**: removed autoreleased Objective-C string caches from `AppContext` (they dangled after the launch autorelease pool drained), switched mutable UI caches/error text to owned fixed buffers, released modal alerts/onboarding windows, fixed empty-`NSString` fallback, and made quiet refresh handle helper removal, unreadable config, Launch at Login changes, and millisecond config mtimes correctly.
- **Helper update/install**: privileged install/uninstall now run under a clean environment, use a root-owned staging directory with staged signature/cdhash/plist-hash verification, re-sign at the final path, roll back on bootstrap failure, share a `/var/run` lock, and reject unload failures; helper installer args remain `<resources> <user> <revision>`.
- **Background operations**: helper install/uninstall, connection confirmation, periodic refresh/probe/hash, menu LED/night commands, and AppleScript status/details now run on libdispatch workers; AppKit updates and `NSScriptCommand` resume happen on the main queue; cancellation is distinguished from failure and logged.
- **Helper daemon**: config persistence failure returns an error without mutating state; sun-schedule fetch tries both candidate binaries, refreshes immediately on wake, rejects stale schedules, and polls at 1s instead of 50ms; wake pipe has CLOEXEC and reassembles partial records; legacy display fallback seeds state from CoreGraphics; disabled mode skips startup writes and retries failed restore; unauthorized/malformed logs are rate-limited, `RLIMIT_FSIZE` was removed, and the log rotates at 8 MiB; shutdown restores LED before waiting on fetch worker.
- **Core hardening**: EINTR retries in poll/connect, unique `O_EXCL|O_NOFOLLOW` + `fsync` config writes, plist parser spacing/comments/PI/CDATA support, socket start error handling and accept-time authorization, socket path ownership/lstat checks, NUL socket-address rejection, late-newline response cap fix, Mach-O command-size bounds, bounded-process partial output on timeout and truncation metadata, SMC C-ABI field-offset assertions; capability manifests and FFI symbol whitelists narrowed per package.
- **Release/security**: tag gate verifies tag ancestry and sensitive-path equality with master; Blood toolchain/installer pinned by commit and SHA-256 with exact version check; repair signing verifies GitHub build attestations; sign-appcast fails closed without key; release script keeps tags/branch checks; workflow failure annotations escape workflow-command metacharacters; CodeQL workflow uses least privilege and adds shellcheck.
- **Tests/docs**: added app state/status/AppleScript-model/cancellation tests, helper status/wake/config/sun/display tests, log-rotation coverage, and a verify-key RFC 8032 vector; tests now total 74 (55 core, 11 app, 7 helper, 1 verify-key). Reconciled README, AGENTS, ARCHITECTURE, STRUCTURE, SECURITY and ADRs with the Blood implementation and actual logging paths.

### Security notes

- Remaining installer limitation: the root script and verification pins still originate in the user-writable app bundle; a full trust boundary requires Developer ID signing and `SMJobBless`/root-owned bootstrap. `/Applications` is admin-group writable, not root-only.
- Repository rulesets now protect `master` and `v*` tags against deletion/force-push; secret-bearing jobs (`scan`, `sign`, `repair-sign`) use the `release` environment with required reviewer `realAbitbol`, while `preflight` runs without secrets.
- VirusTotal scan of the DMG: [scan failed](https://www.virustotal.com/gui/file/1ddbcc94456df8e8edac2dac21dbdca261e4ea5723fd1e1931051a28a817b1fc/detection)

## [1.4.3] - 2026-12-29

### Internal

- **Reduced `std.Unsafe` footprint**: `magsleep.core` and `magsleep.helper` no longer require `std.Unsafe`. The SMC task port now uses the `task_self_trap` FFI call instead of `dlsym` plus a raw pointer read, and AppleScript command dispatch moved into the Objective-C callback bridge so `applescript.blood`, `actions.blood` and `objc_support.blood` are free of `std.Unsafe`. Remaining unsafe code is isolated to `blood/app/main.blood` and vendored `pkg/objc` class registration.
- VirusTotal scan of the DMG: [scan failed](https://www.virustotal.com/gui/file/3a3b2395ca8fa5c29010ddf58b60149645dfae9a2d2551fa32f0dca03915a832/detection)

## [1.4.2] - 2026-12-29

### Fixed

- **"Check for Updates…" no longer terminates the app**: nullable Objective-C sender parameters (`checkForUpdates:`, `terminate:`, `makeKeyAndOrderFront:`) were declared as non-optional `ObjH`; passing an empty handle tripped the Blood Objective-C bridge assertion. They are now `Option<ObjH>` and called with `.None`.
- **Restored menu item icons on macOS 27**: `NSMenuItem` hides images under the default `.automatic` `preferredImageVisibility`; menu items now opt into `.visible`, guarded with `respondsToSelector:` for macOS 15–26 compatibility.
- VirusTotal scan of the DMG: [scan failed](https://www.virustotal.com/gui/file/0219eff3858baba28cb8a1670315b3de1382d6e5e8ddc443152e8082850b6e2b/detection)

## [1.4.1] - 2026-12-28

### Fixed

- **Helper updates from the Blood app now work**: `install-helper.sh` was called with only the helper revision instead of the required `<resources-dir> <user> <revision>` arguments, so the installer treated the revision as the resources directory and failed the bundle integrity check. The app now passes the bundle resources path, the current user, and the bundled helper revision, and surfaces the installer's stderr in failure alerts instead of a generic error.
- VirusTotal scan of the DMG: [scan failed](https://www.virustotal.com/gui/file/2fac674d7a947fe9a6cbc485e606c0d370c72ec4f8c877cd1cd91f288e0e073b/detection)

## [1.4.0] - 2026-12-28

### Changed

- **Full rewrite in Blood 0.0.25**: `magsleep.core`, `magsleep.helper`, `magsleep.app` and `magsleep.verify_key` replace all Swift sources, XCTest suites and SwiftPM tooling. The workspace lives in `workspace.blood` / `blood/`, with vendored `pkg/objc` helpers for runtime class registration. `scripts/build-app.sh` builds with `blood`, fetches Sparkle 2.10.0 into `.build/sparkle/` via `scripts/fetch-sparkle.sh`, uses the pre-generated `packaging/AppIcon.icns`, and loads Sparkle at runtime from `Contents/Frameworks/Sparkle.framework`. Minimum macOS is now 15.0; `make test`/`make lint`/`make install-hooks` and CI use Blood commands; CodeQL no longer analyzes Swift.
- **Onboarding and launch recovery parity**: first-run setup now uses a dedicated AppKit window with Sleep Mode / Always Off choices, Launch at Login switch, Install & Start / Cancel & Quit buttons and in-window error status. Launch recovery shows the waiting hourglass and polls for up to 45 s before offering a reinstall; About offers a direct Kofi support button.

### Added

- **Update Helper… menu item**: shown (and enabled) only while the installed helper differs from the helper bundled with the app; runs the privileged helper install with an admin prompt. The status icon/tooltip also indicate an available helper update, matching the existing launch prompt
- **`get led status details` AppleScript command** and its additive `LED status details` record: `installed`, `running`, `enabled`, `mode`, `nightSchedule`, and `helperUpToDate` (omitted when no helper is installed, or while an installed helper's comparison is still pending; reported as a boolean once complete). Existing `get led status` results are unchanged
- **`magsleep-helper --status`** read-only one-shot: prints one JSON object with `mode`, `enabled`, `nightScheduleEnabled`, `revision`, and `contentHash`, then exits without writing config, touching the SMC, or creating the socket
- **`make doctor`** (`scripts/doctor.sh`): read-only local support diagnostic (no sudo/admin prompts) reporting app/bundle version and build info, codesign verification, quarantine/provenance xattrs, installed/bundled helper status and content-hash/revision comparison, launchd job state, socket owner/mode, and config readability/values as OK/WARN/FAIL lines; exits 1 only on FAIL. Old helpers that predate `--status` are detected read-only and never executed; a capability mismatch between installed and bundled helpers reports the installed helper as outdated instead of falling back to a revision match
- **SPDX SBOM per release** (attached to the GitHub Release and attested with the DMG/ZIP) and **reproducible `.app` payload verification** in CI (two clean builds compared file-by-file)
- **ADRs** under `Documentation/adr/`: ad-hoc signing rationale/limits and undocumented/private APIs + display-detection design

### Fixed

- **Display sleep now actually turns the LED off in Sleep Mode**: the daemon's legacy IODisplayWrangler interest notifications never deliver display-power messages on Apple Silicon, so the LED stayed on while the Mac was awake with only the display asleep. On Apple Silicon the daemon now polls the built-in panel's `IOMFBBrightnessLevel` (`IOMobileFramebuffer`) every second (0 = displays asleep, nonzero = awake), ignores external framebuffer shims (which stay nonzero during `pmset displaysleepnow`), and uses `AppleClamshellState` to avoid a false positive when the lid is closed with an external display; system sleep still works. Unknown readings (including clamshell + external display display-off) leave the current state unchanged
- **Sleep Mode watchdog self-heal was dead**: `CurrentSystemPower` in the dynamic store does not exist on current macOS, so the 3s re-assert never saw live power state and a dropped `systemHasPoweredOn` could pin the LED off. The watchdog now reads `IOPMrootDomain`'s `IOPowerManagement` (`CurrentPowerState` vs `MaxPowerState`, the same source as `pmset -g systemstate`), clears a stale sleep flag + display-asleep flag when it positively reports awake, and treats unknown as unknown (never a false awake)
- **Onboarding stopped racing a fresh install**: post-install state is now applied synchronously before the completion runs so the mandatory mode selection sees `isLoaded` and current config; a failed mode request or install keeps the onboarding window open with an error instead of closing it, and a cancelled admin prompt is reported as cancellation (not "unknown error"). A retained notification observer is removed on deinit, mode cards are proper VoiceOver accessibility elements, and selection changes are announced
- **Launch recovery no longer stacks privileged prompts**: the launch grace poll is cancellable, cancelled when an install starts or the daemon answers, and suppresses mode-failure reconnect prompts during transition; no second admin prompt can open on top of an in-progress install
- **Helper state no longer lies to the menu**: `disable` and `setMode` update app state only on a real daemon ack; successful socket responses apply the daemon's acknowledged config (`mode`, `enabled`, `nightScheduleEnabled`); a missing/corrupt config falls back to the same default as the daemon; a canceled privileged script no longer surfaces as a failure alert
- **Universal (fat) Mach-O reading was still broken**: `MachOContentHash` read fat header fields natively on arm64, so real big-endian universal binaries were rejected and helper update detection silently fell back to revision comparison. Fat magic/cputypes/offsets/sizes are now parsed big-endian for both 32-bit and 64-bit fat containers
- **Bounded subprocess deadlock**: stdout and stderr are now drained concurrently on separate queues (with lock-protected buffers joined by a `DispatchGroup`) instead of one serial queue, so a child filling stderr can no longer block waiting for the stdout drain to finish. The launch-failure path also joins both drains
- **Socket server idle sweep race and stop/start safety**: the idle-client sweep is a `DispatchSourceTimer` on the server's own queue (not a main-run-loop `Timer` racing `clients` on a custom queue), and a bind generation guard stops a cancelled source's late cancel handler from closing a newer bind's listen fd. `idleTimeout` is injectable for tests
- **Release integrity failures now fail closed**: `build-app.sh` refuses to build if the signed helper's cdhash cannot be determined or is malformed (previously it silently omitted the pin), and `install-helper.sh` refuses a missing/empty/malformed `helper-cdhash.txt` instead of skipping the check
- **Notarization submission works**: `notarytool` does not accept a bare `.app`, so `scripts/notarize.sh` now packages the app into a temporary ZIP (`ditto`) before submitting and keeps submission stderr visible
- **VirusTotal output hardened**: scanner output strips control characters and validates the sha256, analysis id, status, verdict shape, and badge; malformed API payloads fail closed with a fixed status. `apply-vt-proof.py` strips control characters from arguments, validates the badge/permalink formats, and replaces an existing proof line instead of duplicating it
- **Update failures are diagnosable**: `Check for Updates…` is disabled with a tooltip instead of silently doing nothing when Sparkle failed to start; app operation and Sparkle load failures are written to `~/Library/Logs/MagSleep/app.log`

### Changed

- **Helper update detection is hash-first**: content-hash comparison is primary with revision fallback (including legacy `"unknown"` behavior), centralized in the pure `HelperLifecycle` type
- **Display monitoring selection**: the daemon polls internal framebuffer brightness when a readable internal `IOMobileFramebuffer` panel exists; only if none exists at startup does it fall back to legacy IODisplayWrangler interest notifications. Polling continues while Disabled without periodic SMC writes; a failed restore-to-system transition is retried, and re-enabling uses the latest tracked display state
- **AppleScript status is live**: `get led status` and `get led status details` perform a live config/socket/hash read at query time instead of returning cached disk state, so the first query no longer reports not-running
- **Status menu and dialogs are centralized**: menu construction lives in `ui.blood`, alert/helper copy in `objc_support.blood`/`ui_copy.blood`, and launch recovery in `actions.blood`; mode actions are disabled during install/reconnect
- **Release pipeline least-privilege job graph**: serialized by a `concurrency` group, with gate verification that `CFBundleVersion` advances past the newest appcast `sparkle:version` and appcast signing/repair seeded from `origin/master`; default-deny permissions; separate `gate`, `build`, `scan`, `attest`, `sign`, `publish` (plus feed-repair) jobs; secrets are scoped to the single step/job that needs them (`VIRUSTOTAL_API_KEY` scan only, `SPARKLE_EDDSA_KEY` sign only); credential-free checkouts; publish and feed commits run only when this run created the release; appcast + VirusTotal proof are committed by CI. A stale feed for an existing release is repaired without rebuilding
- **Deterministic build metadata**: `CFBundleVersion` derives from HEAD's commit timestamp (or `SOURCE_DATE_EPOCH` when no git history) as a 14-digit UTC-seconds value instead of wall-clock time, and `build-info.json` records version/buildNumber/builtBy/commit only (run URL/ref removed; commit is `<sha>-dirty` for a dirty tracked tree), making the `.app` payload reproducible from a commit; DMG/ZIP container timestamps remain outside that claim and Sigstore attestation binds the actual artifacts
- **`make release` preconditions are explicit**: refuses detached HEAD, dirty tree (staged, unstaged, or untracked — the changelog entry must be committed), duplicate local/remote tag, or empty changelog section
- **App logging**: install/update/onboarding/mode/launch-at-login failures and privileged script stderr are appended to `~/Library/Logs/MagSleep/app.log` without adding any debug UI

### Internal

- Daemon pure logic extracted and unit-tested: `DaemonLEDState` + `SystemPowerState` (write dedup, reassert, stale-sleep heal), `DisplayPowerState` (internal brightness, external shims, clamshell guard, malformed registry values)
- `HelperConnection` moved from the app target to `MagSleepCore`; `HelperLifecycle` extracted for hash-first revision fallback; `MachOContentHash` fat parsing fixed and independently tested
- Blood test suite covers core, app, helper and verify-key modules (`blood test`; 74 tests in the current tree, with 41 core tests at the initial rewrite)
- Docs synced to the working tree: README menu/automation/display/update/release instructions, AGENTS.md paths/config/update/display/diagnostics/test list, ARCHITECTURE.md layers/flows/abstractions, STRUCTURE.md file inventory, and new ADRs; README terminal uninstall now removes `/var/run/magsleep.sock`
- VirusTotal scan of the DMG: [scan failed](https://www.virustotal.com/gui/file/c90509e4a55176f1c2f5d5b26dd74c245ec4d9b476498a6c4a2950f476c48a12/detection)

## [1.3.8] - 2026-10-18

### Fixed

- **An outdated helper is now visible**: after declining the "Outdated Helper Detected" prompt, the menu-bar icon switches to a download arrow and the tooltip reads "Helper update available", instead of the app silently continuing with the old helper
- **"Disabled" is no longer reported as successful when the helper is not running**: the daemon owns the persisted config, so the disable could not have stuck — the menu now offers to reconnect instead of claiming success
- **Sleep Mode self-heals a dropped wake event**: the 3 s watchdog cross-checks the live power state, so a missed `systemHasPoweredOn` can no longer pin the LED off
- **Helper update detection now reads universal (fat) Mac-O binaries correctly**: the previous reader used the wrong `fat_arch` entry stride (16 instead of 20 bytes) and mis-read `fat_arch_64` fields, so any non-thin helper silently fell back to a git-revision comparison
- The installer's `wait_for_job_gone` now reports whether the job actually went away rather than always "succeeding" (behaviour is unchanged: callers continue with a warning)

### Changed

- **Night Schedule is dimmed** while the helper is not running or is disabled, since the daemon is what enforces it
- The menu-bar icon may briefly show the "waiting for helper" hourglass at launch: helper liveness is now probed off the main thread instead of blocking it
- **Release pipeline hardening**: the Sparkle signing key and the VirusTotal key are scoped to the individual steps that use them (previously job-wide, so `swift test`/`swift build` could read them), GitHub Actions are pinned to commit SHAs (with Dependabot keeping them current), and the VirusTotal API key is no longer passed in `curl`'s argv
- Install/update failures are now recorded in the unified log (subsystem `com.magsleep.app`) so they can be diagnosed after the fact

### Internal

- The daemon's socket server moved to `MagSleepCore`, and its line-framing and peer-authorization rules were extracted as pure, unit-tested types (`SocketFraming`, `PeerAuthorization`); the suite grew from 95 to 115 tests, including an integration test that drives a real server over a temp-path socket
- `SECURITY.md` now documents the threat model and the install-time integrity check's limits
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/7fadd74ab1603311e150802774f018b18dccd4006c9b03e57bdfb42402d6065d/detection)

## [1.3.7] - 2026-09-22

### Fixed

- **About box text was unreadable in Dark Mode**: the dialog body had no explicit foreground color, so the text view fell back to black on the dark alert background. It now uses the dynamic system text color — white in Dark Mode, near-black in Light Mode
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/27d2ced231af6ac97e73cbd5c9b13cbfb81f271f4565f9c09904f1ed95da25cd/detection)

## [1.3.6] - 2026-09-22

### Changed

- **Menu-bar icon while the helper starts**: during the launch grace period the icon now shows the hourglass ("Waiting for helper…") instead of the warning triangle; the triangle is reserved for a helper that is genuinely absent or not running
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/22a45ac4eb5535a905ca82f669e0632c084dc924a994ee34bd0b234dde3716f0/detection)

## [1.3.5] - 2026-09-22

### Fixed

- **Admin prompt on every reboot**: around login macOS starts the helper at roughly the same time as the app, and on macOS 27 the daemon took 15–25 s to become reachable — its process cold-starts slowly and `IORegisterForSystemPower` blocked for ~8 s *before* the request socket was bound. The app's launch recovery waited only ~4.5 s, then "repaired" the daemon by running the privileged install script — an admin prompt at every boot. The daemon now binds its socket before the IOKit power registrations, and the app waits up to 45 s for the daemon to come up before deciding it needs repair
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/1f9630426d46ecdfcdd6c9a2b4445bd778372fce2f197225551bce55a0193b96/detection)

## [1.3.4] - 2026-09-22

### Fixed

- **"Helper needs updating" prompted forever after upgrading to macOS 27**: macOS 27's `codesign` signs with 16 KB code-signing pages while the bundled helper was built with 4 KB pages, so the embedded signature is a different size — and that changes `__LINKEDIT.vmsize`, which the signing-independent `MachOContentHash` was still comparing. The installed helper therefore never hashed equal to the bundled one and the app offered the helper update at every launch. `__LINKEDIT.vmsize` is now neutralized alongside `filesize` and `LC_CODE_SIGNATURE.datasize`, so only a real code change triggers an update
- **Helper blocked at boot on macOS 27** (stale install): macOS 27's launchd no longer loads a LaunchDaemon plist carrying the `com.apple.quarantine` xattr, and AMFI/AppleSystemPolicy refuses quarantined/provenance-tagged ad-hoc daemons. A helper installed by a pre‑1.3.2 build kept those xattrs and was refused at the first macOS 27 boot, leaving the app unable to reach it. Installing 1.3.4 — whose `install-helper.sh` strips quarantine/provenance from the installed plist and binary — replaces it and restores the helper
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/486edc30f17aa73f8257e7fdb5867070212f98a24750ef473a991f72022cc565/detection)

## [1.3.3] - 2026-08-07

### Fixed

- **Helper update failed on 1.3.2** ("installed helper binary cdhash mismatch after re-sign"): the install-time integrity check compared the re-signed cdhash against the build-time pin, but re-signing recomputes the CodeDirectory with the local `codesign` — a CI-built binary re-signed locally yields a different cdhash for identical code, so a legitimate update was rejected after the old job was already unloaded (helper left not running). The final-path cdhash check is removed; the source-side checks (app bundle signature + bundled-helper cdhash pin) remain and are toolchain-independent
- **Helper update prompts only when there is actually a new binary**: the app now compares a signing-independent content hash of the installed helper against the bundled one (with the git revision as fallback), instead of trusting the recorded revision — so a stale revision file can no longer trigger a bogus update prompt when the installed binary is already current
- VirusTotal scan of the DMG: [1 malicious / 75 engines](https://www.virustotal.com/gui/file/7aff00baa9fe38e5c55d600fdaaf683c4cdb21ead02af6dcca864c6c1da60422/detection)

## [1.3.2] - 2026-08-07

### Fixed

- **Subprocess hang**: the helper and the app could hang forever when a subprocess left a background child holding its output pipe (e.g. `corebrightnessdiag` or the privileged install script) — subprocess runs now always return at their deadline, truncated if necessary
- **Night schedule sunrise**: with the night schedule enabled, the LED stayed off for up to 30 minutes after sunrise; it now returns to macOS control within seconds

### Changed

- **Install hardening**: MagSleep now refuses to install the helper unless the app bundle passes signature validation and the bundled helper binary matches the cdhash recorded at build time — a modified or corrupted app can no longer install a tampered root daemon
- **Release safety**: the release pipeline now fails if the Sparkle update-signing key does not match the public key embedded in the app, instead of shipping an update every client would reject

### Internal

- About-dialog text view extracted from the menu controller; the menu's install-state notification now fires on both install start and finish; the VirusTotal badge update in the release proof is idempotent
- VirusTotal scan of the DMG: [1 malicious / 75 engines](https://www.virustotal.com/gui/file/c0639374cc4e45149053ec2e9d77d6a6a7de6aae82939d700562dc073a2a3d3e/detection)

## [1.3.1] - 2026-08-07

### Added

- SF Symbol icons on the "Launch at Login" and "Quit MagSleep" menu items

### Removed

- **Notification Blink** (the menu toggle that blinked the LED on incoming notifications, shipped in 1.3.0). It read the Notification Center through the **Accessibility API**, and macOS's TCC records Accessibility grants against the app's code-signing identity: for an ad-hoc-signed app that identity is the binary's cdhash, which changes on every build — so the grant would silently break for users on every Sparkle update. There is no way to make the grant survive updates without a trusted (paid Developer ID) signing identity, so the feature is removed rather than shipped broken. The fix is documented in the repo's git history and can be revived if the app ever moves to Developer ID signing
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/8b0b47107c2d709721a9fa18d29bbf723d1a99442fef9a0464f224f8b41e0057/detection)

## [1.3.0] - 2026-08-07

### Added

- **Night Schedule** (optional): a menu toggle that keeps the MagSafe LED off from **sunset to sunrise** — sun times come from macOS (`corebrightnessdiag`), with a 20:00–07:00 fallback when unavailable. Disabled mode always wins
- **Display-sleep → LED off** (part of Sleep Mode): the LED now turns off when the *display* sleeps (not only at full system sleep) and returns to macOS control on screen wake — via IODisplayWrangler IOKit notifications, which work from the system daemon without a GUI session
- **Notification Blink** (optional): a menu toggle that blinks the LED green 5 times when a new notification arrives. It reads the Notification Center through the **Accessibility API** (the same mechanism notifier apps like Bark use): enabling it asks for Accessibility access; if refused, the toggle stays off. A "Dump Notification Center Tree…" menu item saves the AX tree for tuning on specific Macs
- **CI-built releases with provenance**: every release DMG is now built from scratch on GitHub Actions runners — never on a maintainer's machine — with the VirusTotal scan, Sparkle appcast signing, and a Sigstore **build attestation** all performed in CI. Anyone can verify a DMG was GitHub-built (`gh attestation verify MagSleep-x.y.z.dmg --owner realAbitbol`), and every app embeds a `build-info.json` recording who built it and from which commit/workflow run

### Changed

- `make release VERSION=x.y.z` now only does what GitHub needs: it validates the changelog, bumps the version references, commits, tags `vX.Y.Z`, and pushes — the GitHub Actions workflow then builds, scans, signs, attests, and publishes. Local publishing is disabled by design
- Code-quality refactor: the bounded subprocess wait/drain, unix-socket I/O, and socket request dispatch are extracted into shared, unit-tested `MagSleepCore` helpers (`BoundedProcess`, `UnixSocket`, `SocketCommandHandler`), and the helper install flow is collapsed into a single path
- Test suite grown to **99 tests** (socket dispatch, notification detection, subprocess bounds, sockaddr layout, plus the existing config/LED/protocol coverage); SwiftLint and the Periphery dead-code scan run in the git pre-commit hook
- VirusTotal scan of the DMG: [1 malicious / 75 engines](https://www.virustotal.com/gui/file/0b3b597c2b46bd958c03c510f793ea7700e3e511c7f6a7daad214148f184207a/detection)

## [1.2.10] - 2026-08-05

### Fixed

- The reported **"Bootstrap failed: 5: Input/output error"** on fresh installs is now directly addressed: `install-helper.sh` **purges any pre-existing job state** (bootout + clears a disabled override + waits for launchd to fully release it) and **unconditionally re-signs the daemon binary in place** (at its final path, as root) before bootstrap — launchd's validation is stricter than a plain `codesign -v`, and a signature not produced at the path launchd reads, or stale job state, are the classic EIO causes
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/2936db5072fe25f975b2257a268bf854a920aad48ced402e71b931cbb1b95b6c/detection)

## [1.2.9] - 2026-08-05

### Fixed

- Helper install failing with "bootstrap attempt N failed; retrying" (reported by a fresh-install user): `install-helper.sh` now strips quarantine/provenance xattrs from the installed daemon binary, guarantees a valid ad-hoc signature (re-signing it if a copy path disturbed it), retries with a longer settle, and — most importantly — surfaces **launchctl's real error and exit code** so any future failure is diagnosable instead of a generic retry message
- The Sleep Mode card in the onboarding window was cut off ("LED off while the Mac / sleeps, back on when you…"): the card subtitles now wrap up to 3 lines with the correct measurement width, and the cards are slightly taller
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/109eb3766c39ff2af85c0b77e93020e1cb8c3c64142ad5732df4707d62be3482/detection)

## [1.2.8] - 2026-08-05

### Changed

- Every release DMG is now uploaded to **VirusTotal** before publishing: the verdict appears as a README badge and as a proof line in this changelog (requires the `VIRUSTOTAL_API_KEY` environment variable; the scan is skipped with a warning when it's absent)
- VirusTotal scan of the DMG: [0 malicious / 75 engines](https://www.virustotal.com/gui/file/ecac361ef84760f969ecac169989f67aa763ecfdcde89586b70838c80a7912b1/detection)

## [1.2.7] - 2026-08-05

### Changed

- The menu bar version header is **greyed** again — the same dimmed header other menu-bar apps use — reverting the v1.2.6 "no longer greyed" change (the greyed look reads more naturally)

## [1.2.6] - 2026-08-05

### Changed

- The menu bar **version header is no longer greyed** (bold, normal text color)

### Removed

- **Shortcuts (App Intents)**: the SwiftPM build path cannot emit the AppIntents metadata (`Metadata.appintents`) the Shortcuts app requires, so the actions never appeared — the code was removed rather than shipped dead. **AppleScript remains the automation surface** (fully supported and verified)

## [1.2.5] - 2026-08-05

### Added

- **Automation**: MagSleep is now scriptable from **Shortcuts** (App Intents: Set LED Mode, Turn LED Off, Turn LED On, Get LED Status) and **AppleScript** (`set led mode`, `turn LED off`, `turn LED on`, `get led status`) — both route through the same socket requests as the menu items
- The menu bar menu now shows a **bold "MagSleep v1.2.5" header**

### Changed

- The mode→command mapping is now centralized once in `MagSleepCore.LEDMode` (shared by the menu, Shortcuts, and AppleScript) and pinned to the daemon's `RequestCommand` vocabulary, so the three surfaces can never drift

## [1.2.4] - 2026-08-05

### Changed

- The helper is now reinstalled only when helper-affecting code actually changes: the app compares the installed helper's **revision** (last commit touching the helper, the shared core it links, or its LaunchDaemon plist) against the bundled revision, instead of the app version — so the unchanged helper is no longer reinstalled on every app update. The About window shows "Helper up to date: Yes/No" instead of a helper version number; Report a Problem shows the helper revision for triage

## [1.2.3] - 2026-08-05

### Added

- **First-run onboarding window**: installs the helper, picks Sleep Mode vs Always Off, and sets Launch at Login in one step. Modern macOS layout — app-icon header, tappable mode cards, and a Launch-at-Login switch. Onboarding is mandatory: the app cannot function without the helper, so the only ways out are installing it or **Cancel & Quit** (a declined admin prompt shows an in-window error and lets the user retry)
- **Report a Problem…** menu item: opens the GitHub issue tracker with app/helper versions pre-filled

### Changed

- The menu no longer shows a redundant greyed status line at the top — state is conveyed by the menu bar icon and the mode checkmarks
- The mode checkmark now reflects the persisted config immediately at launch (previously it stayed unchecked until the 15s refresh timer fired when the helper was healthy)
- `make release` uses the release's `CHANGELOG.md` section as the GitHub release body and Sparkle update notes

### Removed

- **Homebrew distribution** (cask + `realAbitbol/homebrew-tap` publishing): Homebrew is phasing out casks that require Gatekeeper overrides for unnotarized apps on September 1, 2026, so the DMG is the sole distribution channel

## [1.2.2] - 2026-08-05

### Removed

- **Copy Diagnostics** menu item (and the now-unused SMC read APIs it relied on)
- `SemanticVersion` from `MagSleepCore` (unused since Sparkle replaced the custom update checker)

### Changed

- Helper daemon entry point now uses `@main` instead of top-level code, so the
  Periphery dead-code scan can trace the real entry point (previously it
  reported the entire daemon as dead code)
- Added a `.swiftlint.yml` and fixed all SwiftLint violations
- Git **pre-commit hook** (`make install-hooks`): runs SwiftLint, Periphery,
  `swift test`, and a warnings-as-errors build; commits are blocked if any fail
- Test coverage expanded from 28 to 49 tests (config decode edge cases,
  socket protocol malformed-input handling, SMC pure logic)

## [1.2.1] - 2026-08-05

### Fixed

- Unix socket permissions (`fchmod` → `chmod`): the app could not connect to
  the helper because the socket stayed at its root-only bind-time mode
- Double admin prompt after a helper update (daemon-recovery reinstall race)

## [1.2.0] - 2026-08-05

### Added

- **In-app updates via Sparkle** (checks twice a day, installs in place) —
  replaces the manual DMG downloads
- `make release` automation: test, DMG + update ZIP, appcast signing, tag,
  push, GitHub Release

### Changed

- Unix-domain socket IPC replaces the `/tmp` request file (request/ack/error,
  peer-UID validation)
- Post-install connection confirmation with a "Can't connect to helper"
  reinstall prompt
- README restructured: user guide first (install/use/update/uninstall), then
  developer docs

## [1.1.1] - 2026-08-05

### Fixed

- Hardened `install-helper.sh`: installs are serialized (`lockf`), wait for
  launchd to release the old job, retry bootstrap, and validate before loading
  (addresses "Bootstrap failed: 5: Input/output error")
- No SMC traffic while Disabled on power-source changes; fail-closed peer auth

## [1.1.0] - 2026-08-05

### Added

- Unix-domain socket IPC replacing the request-file protocol (real request
  acks, `getpeereid` peer checks, no polling)
- XCTest suite for `MagSleepCore` (config decoding, LED target logic, SMC
  layout, socket protocol, version comparison)
- Config-directory watching for instant UI updates; Copy Diagnostics menu item
- `make test`, `make notarize` (graceful without a cert)

### Changed

- Persistent SMC connection (no open/close churn); zero SMC traffic while
  Disabled
- Chained startup prompts (no overlapping dialogs)

## [1.0.1] - 2026-08-04

### Fixed

- First public patch release fixes

## [1.0.0] - 2026-08-03

### Added

- Initial release: turn the MagSafe LED off during sleep (and Always Off mode)
  on Apple Silicon MacBooks with MagSafe 3
