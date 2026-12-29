# MagSleep Audit Report — Blood 0.0.25 Tree

**Date:** 2026-12-29
**Scope:** current Blood workspace (`blood/core`, `blood/helper`, `blood/app`, `blood/tools/verify-key`, vendored `objc`), packaging, scripts, workflows, and documentation.
**Nature:** full architecture, security, correctness, memory/performance, CI, and test audit.

> The previous 2026-10-18 report described the deleted Swift/Lethen tree (95 XCTests, `Sources/`,
> Sparkle 2.9.5). That tree no longer exists. This file was replaced with the current Blood audit summary.

## Architecture

Two-process design is sound:

- `MagSleep.app`: unprivileged AppKit menu-bar UI, AppleScript commands, Sparkle runtime loading,
  onboarding, helper lifecycle orchestration, and a read-only SMC capability probe.
- `magsleep-helper`: root LaunchDaemon owning AppleSMC writes, sleep/wake handling, display polling,
  night schedule, config persistence, and authenticated Unix-socket IPC.
- `magsleep.core`: shared pure logic (config codec/store, protocol, socket server/client, Mach-O hash,
  schedule, LED/display state machines) plus POSIX/IOKit FFI boundaries.

Platform boundary: AppKit/Objective-C and IOKit/SMC require `std.Unsafe` FFI. Unsafe code is confined to
`blood/app/main.blood` (Objective-C callbacks/class registration and background bridge),
`blood/third_party/objc/class_builder.blood`, and narrow FFI wrappers; business logic and tests are safe Blood.

## Findings and status

### Critical

| Finding | Status |
|---|---|
| Cached autoreleased `NSString` handles in `AppContext` caused use-after-free after autorelease-pool drain. | **Fixed.** State caches are owned fixed buffers; no unretained ObjC handles are stored across callbacks. |
| Privileged installer inherited attacker-controlled environment. | **Fixed.** `osascript` and inner privileged shell run under `env -i` with fixed `PATH`/`LANG`; scripts use absolute tools. |
| Root executed mutable installer scripts from a user-writable app bundle. | **Mitigated and documented.** Root-owned staging, staged signature/cdhash/plist-hash verification, final re-sign, rollback, shared lock, and clean environment. Full Developer ID + `SMJobBless` remains a paid-signing limitation. |

### High

| Finding | Status |
|---|---|
| Main-thread blocking during helper install, probes, hashing, menu commands, timer refresh, and AppleScript status. | **Fixed.** Install/uninstall/confirmation, refresh/hash/probe, menu commands, and AppleScript status/details now run on background dispatch queues; AppKit updates and `NSScriptCommand` resume run on main. |
| Helper installer TOCTOU and non-atomic update with no rollback. | **Fixed.** Staged verification, backup, EXIT/signal rollback, bootstrap retries, plist pin, and shared install/uninstall lock. |
| Unbounded helper log growth / `RLIMIT_FSIZE` restart loop. | **Fixed.** `RLIMIT_FSIZE` removed; helper rotates `helper.log` at 8 MiB and reopens stdio; unauthorized/malformed request logs are rate-limited. |
| Config save failure still returned success and diverged state. | **Fixed.** Persist failure returns an error response without committing in-memory config or applying the LED change. |
| Stale app state after helper removal, uninstall login item, onboarding prompt, cancelled auth, helper recovery. | **Fixed.** Quiet refresh clears upgrade state and detects helper removal; uninstall unregisters login item; onboarding prompt marker persists; cancellation is a clean no-op; startup/launch recovery paths restored. |
| Release tag could execute modified scripts and expose release secrets. | **Mitigated in workflow + repository settings.** Release workflow verifies tag ancestry and sensitive-path equality with `master`; protected `v*` tags and `master` rulesets plus a required-reviewer `release` environment were configured on GitHub. |

### Medium / hardening

- Core EINTR retry, safe atomic `O_EXCL|O_NOFOLLOW` temp config writes with `fsync`, XML/plist parser hardening, socket start checks, peer authorization at accept time, socket path validation, late-newline frame cap, Mach-O bounds checks: **fixed with tests**.
- Wake pipe `CLOEXEC` and partial-record reassembly, legacy display seed, sun schedule fallback/refresh/validation, shutdown ordering, daemon status extraction, config-persist transaction, status and rotation tests: **fixed**.
- Release supply chain: pinned Blood toolchain archive/commit/hash and exact version check, repair attestation verification, fail-closed appcast signing, artifact retention 14 days, shellcheck and CodeQL static checks: **fixed**.
- App memory: duplicate startup hashing removed; bundled/installed helper hashes cached; single-pass streaming Mach-O hash; menu/status image/tooltip updates cached; Sparkle auto-check defaults made explicit in `Info.plist`: **fixed**.
- `pkg/ui` is not used because its documented API does not expose `NSStatusItem`/`NSMenu`/`NSScriptCommand`/Sparkle/`SMAppService`. AppKit via vendored `pkg/objc` remains the correct layer.

## Test and verification status

- `blood check`: passed
- `blood lint`: exit 0
- `blood test`: **74 passed, 0 failed** (core, app, helper, verify-key)
- Shell scripts: `bash -n` and `shellcheck -S warning` passed
- Workflow YAML parse and `run` block syntax checks passed
- Local build and `codesign --verify --deep --strict` verified
- CodeQL Actions + Python scan validated on `ubuntu-latest`; Blood has no CodeQL language support.

## Remaining documented limitation

- **Developer ID signing/notarization** is required for a fully trusted root helper installation (`SMJobBless`/`SMAppService` with a code-signing requirement). Without the paid Apple Developer Program, the staged/cdhash/pinned rollback flow and clean-environment hardening are the strongest available local protections; this limitation is documented in `SECURITY.md` and ADR 0001.
- Hosted macOS arm64 runner capacity is a GitHub-side queue constraint; the release workflow is hardened so one arm64 acquisition is sufficient and all later jobs are resumable on abundant runners.
