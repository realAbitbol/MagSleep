# Codebase Structure

## Directory Layout

```
MagSleep/
├── workspace.blood            # Blood workspace manifest (toolchain 0.0.25)
├── package.lock               # Locked dependency metadata
├── blood/
│   ├── core/                  # magsleep.core shared library + sibling tests
│   ├── helper/                # magsleep.helper privileged LaunchDaemon
│   ├── app/                   # magsleep.app menu bar app
│   ├── tools/verify-key/      # magsleep.verify_key Sparkle key verifier
│   └── third_party/objc/      # vendored pkg/objc helpers (handles, ClassBuilder, dispatch)
├── packaging/                 # Info.plist template, LaunchDaemon plist, sdef, AppIcon.icns
├── scripts/                   # Build, Sparkle fetch, release, runtime helper, support scripts
├── Documentation/adr/         # ADRs (ad-hoc signing, display detection)
├── appcast/                   # Sparkle appcast feed
├── .github/workflows/         # release.yml, codeql.yml
├── dist/                      # Build output (MagSleep.app, DMG, ZIP, SBOM) — gitignored
└── .build/                    # Blood build/cache + .build/sparkle — gitignored
```

## Packages

**`blood/core` (`magsleep.core`, no entry):**
- Shared pure/FFI library used by app, helper and tests.
- Files: `constants.blood`, `config.blood`, `led_mode.blood`, `socket_protocol.blood`, `socket_framing.blood`, `peer_authorization.blood` (via socket_server tests), `command_handler.blood`, `posix.blood`, `helper_connection.blood`, `socket_server.blood`, `smc.blood`, `macho_hash.blood`, `helper_versioning.blood` / `helper_lifecycle.blood`, `sun_schedule.blood`, `bounded_process.blood`, `daemon_led_state.blood`, `display_power_state.blood`, `time.blood`.
- Tests: `core_tests.blood`, `framing_auth_tests.blood`, `state_tests.blood`, `sun_schedule_tests.blood`, `bounded_process_tests.blood`, `macho_content_hash_tests.blood`, `socket_server_tests.blood`, `helper_connection_tests.blood` (41 tests).

**`blood/helper` (`magsleep.helper`, entry `magsleep.helper.main`):**
- `main.blood` — entry, `--reset`, `--status`, daemon startup.
- `io.blood` — IOKit/CoreFoundation/SystemConfiguration/libdispatch FFI, framebuffer/registry parsing, power registration, console uid.
- `power.blood` — event loop, socket handlers, SMC/display/night schedule logic, sun worker, shutdown.
- `status.blood` — read-only status JSON.
- `config_io.blood`, `log.blood`.

**`blood/app` (`magsleep.app`, entry `magsleep.app.main`):**
- `main.blood` — class registration, single-instance check, NSApplication setup, callbacks, AppleScript command IMP shims and the raw ObjC callback bridge. The only app file requiring `std.Unsafe`.
- `objc_support.blood` — custom `ObjH` handles, `@objc` services for Foundation/AppKit/ServiceManagement/Sparkle/Command, and safe menu/alert/URL helpers.
- `state.blood` — Copy `AppContext`, helper/config/upgrade evaluation, menu/status refresh.
- `ui.blood` — status item/menu construction and main menu.
- `actions.blood` — menu actions, startup/onboarding/update prompts, install/uninstall flows, Sparkle setup.
- `helper_manager.blood` — socket command wrapper, privileged scripts, connection confirmation, status details.
- `applescript.blood` — status/details payloads and safe AppleScript command logic.
- `ui_copy.blood` — exact titles, tooltips and dialog copy.
- Tests: `ui_tests.blood`, `helper_manager_tests.blood`, `actions_tests.blood` (5 tests: menu image visibility, menu wiring, helper install args, percent-encoding, installer error detail).

**`blood/tools/verify-key` (`magsleep.verify_key`, entry `magsleep.verify_key.main`):**
- Verifies `SPARKLE_EDDSA_KEY` derives `SUPublicEDKey` from `packaging/Info.plist`; exit 1 with guidance on errors.

**`blood/third_party/objc`:**
- Vendored pkg/objc 0.0.25 sources (`objc.blood`, `retained.blood`, `class_builder.blood`, `main_thread.blood`, `block.blood`, `try.blood`, `weak.blood`, `cg.blood`) so local workspace checks inherit `std.Unsafe` permission for runtime class registration. No tests copied.

## Packaging and Scripts

- `packaging/Info.plist` — bundle identity, `LSMinimumSystemVersion` 15.0, `SUFeedURL`, `SUPublicEDKey`, scripting keys, placeholders `MAGSLEEP_VERSION`/`MAGSLEEP_BUILD`.
- `packaging/com.magsleep.helper.plist` — LaunchDaemon job.
- `packaging/MagSleep.sdef` — AppleScript suite/classes (`SetLEDModeCommand`, `TurnLEDOffCommand`, `TurnLEDOnCommand`, `GetLEDStatusCommand`, `GetLEDStatusDetailsCommand`) and `LED status details` record.
- `packaging/AppIcon.icns` — pre-generated static icon asset.
- `scripts/build-app.sh` — Blood builds app/helper, fetches Sparkle, assembles/signs bundle, cdhash pin, revision, build-info.
- `scripts/fetch-sparkle.sh` — pinned Sparkle 2.10.0 download, SHA-256 check, cache `.build/sparkle`.
- `scripts/sign-appcast.sh` — builds/runs Blood verify-key, uses `.build/sparkle/bin/generate_appcast`, guards URL/signature.
- `scripts/install-helper.sh`, `scripts/uninstall-helper.sh` — bundled runtime admin scripts.
- `scripts/doctor.sh` — read-only diagnostic.
- `scripts/release.sh`, `scripts/build-dmg.sh`, `scripts/notarize.sh`, `scripts/virustotal-scan.sh`, `scripts/apply-vt-proof.py`.
- `scripts/git-hooks/pre-commit` — runs `blood check`, `blood lint`, `blood test`, and arm64 builds of app/helper.

## CI

- `.github/workflows/release.yml` — gate → build (Blood install, `blood test`, two clean builds + payload diff, DMG/ZIP/SBOM) → scan → attest → sign (Blood verifier + appcast) → publish; plus feed-repair jobs.
- `.github/workflows/codeql.yml` — weekly CodeQL for Actions and Python.

## Conventions

- Blood package files use `namespace magsleep.<area>`; core cross-references are fully qualified `magsleep.core.*`; no `import` statement exists.
- FFI declarations live in `extern service` blocks; callbacks are `@c_fn` with no `needs` and open required services via nested `provide`.
- AppKit/ObjC selectors use custom `ObjH` handles; nullable ObjC returns use `Option<ObjH>`; custom classes register through vendored `objc.ClassBuilder` with `_ctx` u64 ivar pointing to malloc'd `AppContext`.
- Sparkle is runtime-loaded; no `-framework Sparkle`.
- Tests are sibling `*_tests.blood` files using `blood test`.
