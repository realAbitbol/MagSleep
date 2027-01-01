## Building from source

Building requires **Blood 0.0.30** (`$HOME/.blood/bin/blood`) and Apple Clang 17+ (Xcode Command Line Tools). Sparkle 2.10.0 is fetched into `.build/sparkle/` by `scripts/fetch-sparkle.sh` (SHA-256 pinned) and loaded at runtime from the app's `Contents/Frameworks`.

```bash
git clone <repo-url>
cd MagSleep
make app VERSION=1.5.8    # build dist/MagSleep.app
make install              # copy the built app to /Applications
# or
make dmg VERSION=1.5.8    # dist/MagSleep-1.5.8.dmg
```

## Build targets

| Command | Result |
|---------|--------|
| `make app VERSION=x.y.z` | Build `dist/MagSleep.app` with that version |
| `make dmg VERSION=x.y.z` | `dist/MagSleep-<version>.dmg` |
| `make install` | Copy `dist/MagSleep.app` to `/Applications` (replacing any existing app; requires write access to `/Applications`). If the app already exists it is copied as-is and `VERSION` is ignored; if it is missing, the prerequisite build runs with the given/default `VERSION`. Copies the app only — it does not install or update the helper |
| `make run` | Open `dist/MagSleep.app`, building it only if it does not exist yet |
| `make test` | Run `blood test` (Blood core + app + helper + agent + verify-key test suites) |
| `make lint` | Run `blood check` + `blood lint` (also runs in the git pre-commit hook) |
| `make doctor` | Read-only support diagnostic (no sudo, no admin prompt): app/helper status and hashes, launchd job, socket, config, xattrs, codesign; prints OK/WARN/FAIL per check and exits 1 only on FAIL |
| `make install-hooks` | Install the git pre-commit hook (`blood check`, `blood lint`, `blood test`, arm64 builds) |
| `make notarize` | Sign + notarize with a Developer ID cert if present (skips gracefully without one) |
| `make release VERSION=x.y.z` | **CI-only release driver**: validate changelog, bump version refs, commit, tag `vx.y.z`, push — CI builds + publishes (no local build) |
| `make clean` | Remove `.build` and `dist` |

The app version is written to the app's `Info.plist`; `CFBundleVersion` is a deterministic 14-digit UTC timestamp (seconds resolution) derived from HEAD's commit timestamp (or `SOURCE_DATE_EPOCH`), and `build-info.json` records the commit as `<sha>-dirty` when the tree has uncommitted or untracked files. The **helper revision** (last commit touching helper-affecting code: `blood/helper`, `blood/core`, `packaging/com.magsleep.helper.plist`, `scripts/install-helper.sh`, or `scripts/uninstall-helper.sh`) is embedded as `helper-revision.txt`; `build-app.sh` also embeds `helper-cdhash.txt` and `helper-plist-sha256.txt`, and `install-helper.sh` verifies staged copies, re-signs at the final path, and rolls back on bootstrap failure. On launch the app compares **content hashes** of the bundled and installed helper first, with the revision as fallback.

## Logs and diagnostics

- App helper-operation failures/cancellations, mode-request and Launch at Login failures, and Sparkle load/start failures: `~/Library/Logs/MagSleep/app.log` (64 KiB tail cap)
- Helper daemon output: `/Library/Logs/MagSleep/helper.log` (rotates at 8 MiB to `helper.log.1`)
- `make doctor` checks the app bundle, helper installation, LaunchDaemon registration, socket, config, xattrs, and code signature without modifying anything.

## Tests

`make test` runs `blood test` over the workspace (87 tests: 62 in `blood/core`, 15 in `blood/app`, 8 in `blood/helper`, 1 in `blood/agent`, 1 in `blood/tools/verify-key`): request → config transitions, config decoding/fallback and safe atomic writes, LED target logic, the pure daemon LED state machine and watchdog self-heal, dormant cable transitions, agent signal state/blink/expiry/command lifetimes, display-power state parsing and clamshell rules, SMC layout/offset assertions/constants, socket protocol round-trips and escaping, socket framing/peer authorization/path ownership, the `HelperConnection` client, live socket-server integration (responder-none daemon path, idle sweep, restart, client cap), bounded subprocess execution/truncation/partial-timeout output, Unix socket helpers, Mach-O content hashing (thin + fat 32/64-bit, big-endian headers, lipo fixtures), helper lifecycle and version/hash precedence, sun schedule parsing/freshness, app menu/status/dormant copy, agent window style/visibility, AppleScript status records, SMAppService nullable-pointer regression, helper install argument ordering, helper status JSON/log rotation/wake buffering/sun-fetch/display-sleep conversion, agent CLI command mapping, and the verify-key RFC 8032 vector.
