# Codebase Structure

## Directory Layout

```
MagSleep/
├── workspace.blood            # Blood workspace manifest (toolchain 0.0.29)
├── agent_notifications.txt    # AI agent instructions for MagSleep notifications
├── package.lock               # Locked dependency metadata
├── blood/
│   ├── core/                  # magsleep.core shared library + sibling tests
│   ├── helper/                # magsleep.helper privileged LaunchDaemon
│   ├── app/                   # magsleep.app menu bar app
│   ├── agent/                 # magsleep.agent CLI (magsleep-agent)
│   ├── tools/verify-key/      # magsleep.verify_key Sparkle key verifier
│   └── third_party/objc/      # vendored pkg/objc helpers (handles, ClassBuilder, dispatch)
├── packaging/                 # Info.plist template, LaunchDaemon plist, sdef, AppIcon.icns
├── scripts/                   # Build, Sparkle fetch, release, runtime helper, support scripts
├── Documentation/             # user guides (INSTALL, USAGE, AGENT_SIGNALS, AUTOMATION, DEVELOPMENT, RELEASING), menu-1.5.0.png, adr/
├── appcast/                   # Sparkle appcast feed
├── .github/workflows/         # release.yml, codeql.yml
├── dist/                      # Build output (MagSleep.app, DMG, ZIP, SBOM) — gitignored
└── .build/                    # Blood build/cache + .build/sparkle — gitignored
```

## Packages

**`blood/core` (`magsleep.core`, no entry):**
- Shared pure/FFI library used by app, helper and tests.
- Files: `constants.blood`, `config.blood`, `led_mode.blood`, `socket_protocol.blood`, `socket_framing.blood` (including `is_peer_allowed`), `command_handler.blood`, `posix.blood`, `helper_connection.blood`, `socket_server.blood`, `magsafe.blood`, `smc.blood`, `macho_hash.blood`, `helper_lifecycle.blood`, `sun_schedule.blood`, `bounded_process.blood`, `daemon_led_state.blood`, `agent_signal.blood`, `display_power_state.blood`, `time.blood`.
- Tests: `core_tests.blood`, `framing_auth_tests.blood`, `state_tests.blood`, `sun_schedule_tests.blood`, `bounded_process_tests.blood`, `macho_content_hash_tests.blood`, `socket_server_tests.blood`, `helper_connection_tests.blood`, `agent_signal_tests.blood` (62 tests).

**`blood/helper` (`magsleep.helper`, entry `magsleep.helper.main`):**
- `main.blood` — entry, `--reset`, `--status`, daemon startup.
- `io.blood` — IOKit/CoreFoundation/CoreGraphics/SystemConfiguration/libdispatch FFI, framebuffer/registry parsing, power registration, console uid, fallback display state.
- `power.blood` — event loop, socket handlers, config-persist transaction, SMC/display/night schedule logic, MagSafe cable poll and dormant state, sun worker, wake buffer, shutdown.
- `status.blood` — read-only status JSON.
- `config_io.blood`, `log.blood`.
- Tests: `helper_tests.blood` (8 tests: status JSON, log limiting, log rotation, wake buffer, persist-failure response, sun-fetch status, sun-worker EOF exit, CoreGraphics display state).

**`blood/app` (`magsleep.app`, entry `magsleep.app.main`):**
- `main.blood` — class registration, single-instance check, NSApplication setup, callbacks, AppleScript command IMP shims, background dispatch worker/service layer, and the raw ObjC callback bridge. The only production app file requiring `std.Unsafe` (`ui_tests.blood` also uses it in tests).
- `objc_support.blood` — custom `ObjH` handles, `@objc` services for Foundation/AppKit/ServiceManagement/Sparkle/Command, dispatch bindings, and safe menu/alert/URL helpers.
- `state.blood` — Copy `AppContext`, owned fixed-buffer caches, helper/config/upgrade evaluation, menu/status refresh.
- `ui.blood` — status item/menu construction and main menu.
- `actions.blood` — menu actions, startup/update prompts, async install/uninstall flows, Sparkle setup.
- `helper_manager.blood` — socket command wrappers (with daemon config ack), privileged scripts, connection confirmation, status details, retained app log.
- `applescript.blood` — status/details payload model and safe AppleScript command logic.
- `ui_copy.blood` — exact titles, tooltips and dialog copy.
- `agent_notifications.blood` — copy-paste agent instruction prompt, **Set agent notifications** window, and pasteboard copy action.
- Tests: `ui_tests.blood`, `helper_manager_tests.blood`, `actions_tests.blood`, `state_tests.blood` (15 tests: state/status precedence including dormant, cancellation, AppleScript status record, async command job, menu image visibility, menu ordering, removed items, dormant menu tooltip/header, agent window style/visibility, helper install args, error detail, concurrent state merge).

**`blood/agent` (`magsleep.agent`, entry `magsleep.agent.main`):**
- `magsleep-agent` CLI: `done` / `needs-input` / `clear` → authenticated helper socket commands; bundled in `MagSleep.app/Contents/Resources/magsleep-agent`.
- Tests: `agent_tests.blood` (1 test for command mapping).

**`blood/tools/verify-key` (`magsleep.verify_key`, entry `magsleep.verify_key.main`):**
- Verifies `SPARKLE_EDDSA_KEY` derives `SUPublicEDKey` from `packaging/Info.plist`; exit 1 with guidance on errors.
- Tests: `verify_key_tests.blood` (1 RFC 8032 Ed25519 public-key vector).

**`blood/third_party/objc`:**
- Vendored pkg/objc 0.0.25 sources (`objc.blood`, `retained.blood`, `class_builder.blood`, `main_thread.blood`, `block.blood`, `try.blood`, `weak.blood`, `cg.blood`) so local workspace checks inherit `std.Unsafe` permission for runtime class registration. No tests copied.

## Packaging and Scripts

- `packaging/Info.plist` — bundle identity, `LSMinimumSystemVersion` 15.0, `SUFeedURL`, `SUPublicEDKey`, scripting keys, placeholders `MAGSLEEP_VERSION`/`MAGSLEEP_BUILD`.
- `packaging/com.magsleep.helper.plist` — LaunchDaemon job.
- `packaging/MagSleep.sdef` — AppleScript suite/classes (`SetLEDModeCommand`, `TurnLEDOffCommand`, `GetLEDStatusCommand`, `GetLEDStatusDetailsCommand`) and `LED status details` record.
- `packaging/AppIcon.icns` — pre-generated static icon asset.
- `scripts/build-app.sh` — Blood builds app/helper/agent CLI with `--release --opt=z --lto=full`, fetches Sparkle, copies `agent_notifications.txt`, assembles/signs bundle, helper cdhash + LaunchDaemon plist SHA-256 pins, revision, build-info.
- `scripts/fetch-sparkle.sh` — pinned Sparkle 2.10.0 download, SHA-256 check, cache `.build/sparkle`.
- `scripts/sign-appcast.sh` — fails closed without `SPARKLE_EDDSA_KEY`, verifies key/public-key match (Blood or Python), uses `.build/sparkle/bin/generate_appcast`, guards URL/signature.
- `scripts/install-helper.sh`, `scripts/uninstall-helper.sh` — bundled runtime admin scripts with clean environment, `/var/run/magsleep-install.lock` directory locking, root-owned staging and rollback on install, staged verification, and uninstall removal/reset.
- `scripts/uninstall-cleanup.sh` — post-exit user cleanup for preferences, logs, caches, saved state, and the app bundle, with path validation.
- `scripts/doctor.sh` — read-only diagnostic.
- `scripts/release.sh`, `scripts/build-dmg.sh`, `scripts/notarize.sh`, `scripts/virustotal-scan.sh`, `scripts/apply-vt-proof.py`, `scripts/verify-sparkle-key.py` (Python fallback verifier).
- `scripts/git-hooks/pre-commit` — runs `blood check`, `blood lint`, `blood test`, and arm64 builds of app/helper/agent.

## CI

- `.github/workflows/release.yml` — gate (tag ancestry + sensitive-path equality with master) → preflight → build (pinned Blood install, `blood check`/`blood lint`/`blood test`, two clean builds + payload diff) → package (DMG/ZIP/SBOM on macOS) → scan (Ubuntu) → attest → sign (macOS appcast) → publish; plus attestation-verified feed-repair jobs.
- `.github/workflows/codeql.yml` — weekly CodeQL for Actions and Python plus a shellcheck job.

## Conventions

- Blood package files use `namespace magsleep.<area>`; core cross-references are fully qualified `magsleep.core.*`; no `import` statement exists.
- FFI declarations live in `extern service` blocks; callbacks are `@c_fn` with no `needs` and open required services via nested `provide`.
- AppKit/ObjC selectors use custom `ObjH` handles; nullable ObjC returns use `Option<ObjH>`; custom classes register through vendored `objc.ClassBuilder` with `_ctx` u64 ivar pointing to malloc'd `AppContext`.
- Sparkle is runtime-loaded; no `-framework Sparkle`.
- Tests are sibling `*_tests.blood` files using `blood test`; current total is 87 (62 core, 15 app, 8 helper, 1 agent, 1 verify-key).
- `blood-lint.json` allows `empty_catch_swallow`, `silent_catch`, and `unsafe_text_push_byte` for privilege-boundary best-effort cleanup and byte-oriented protocol builders. It also allows `large_copy_struct`: the only remaining large `Copy` structs are `AppContext`, `BackgroundResult`, and `StatusJob`, which cross C/libdispatch callbacks through `MutPtr.read`/`write` (those APIs require `Copy`). Intentional swallows and callback structs should be reviewed explicitly in code review.
- Root `install-helper.sh` uses the `/var/run/magsleep-install.lock` directory as its only pre-verification write and removes it on exit; all other privileged writes happen after bundle/pin validation.
- The release workflow requires protected `v*` tags and protected `master` branch rules (required review for workflows/scripts); these are repository settings, not YAML-enforceable.
