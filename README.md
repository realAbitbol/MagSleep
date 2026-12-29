<div align="center">

<img width="300" height="300" alt="MagSleep" src="https://github.com/user-attachments/assets/be61ac1c-3fd5-48c2-9749-7b62d5d10916" />

# MagSleep

A tiny macOS menu bar app that turns off your MagSafe LED when the MacBook sleeps, and hands it back to macOS when it wakes.
Or to turn it off completely.

Perfect for a dark bedroom: no green/amber glow from the charger while you sleep.

![Platform](https://img.shields.io/badge/macOS-15%2B-blue)
![Arch](https://img.shields.io/badge/Apple%20Silicon-arm64-black)
![Language](https://img.shields.io/badge/Blood-0.0.25-orange)
![License](https://img.shields.io/badge/personal%20use-welcome-lightgrey)

<!-- VT_BADGE -->
[![VirusTotal](https://img.shields.io/badge/VirusTotal-0%20malicious%2F74-4c1?logo=virustotal)](https://www.virustotal.com/gui/file/76598988611ba88008df694351cd2a6b7a8fca733dd8f8945e767160c33f6170/detection)
<!-- /VT_BADGE -->

</div>

<div align="center">
<img width="440" height="600" alt="MagSleep menu bar menu showing Sleep Mode, Always Off, Disabled, Launch at Login, Night Schedule, Check for Updates, Report a Problem, Uninstall, About, Buy me a coffee, and Quit MagSleep" src="https://github.com/user-attachments/assets/80ac5236-0ac9-4282-aa96-4d36306b2c93" />
</div>

## Features

- **Sleep Mode** — turns the MagSafe LED off while the Mac sleeps, restores it to macOS on wake (also turns it off when just the *display* sleeps)
- **Always Off** — keeps the LED off at all times (re-asserted even when you plug/unplug the charger)
- **Disabled** — hands the LED back to macOS entirely, whenever you want
- **Night Schedule** — keeps the LED off from sunset to sunrise (optional, sun times come from macOS)
- **Launch at Login** — starts MagSleep automatically when you log in
- **In-app updates** — Sparkle 2.10.0 loaded at runtime from the bundled framework; checks automatically twice a day and installs in place
- **VirusTotal-scanned** — every release DMG is uploaded to VirusTotal before publishing; the badge above links to the current scan result
- Lives quietly in the menu bar; the helper keeps working even if you quit the app

## Why Blood?

MagSleep is written in **Blood 0.0.25**. The menu-bar app is a native arm64 AppKit executable built by Blood, talking to AppKit, Foundation and the macOS runtime through direct Objective-C bindings. No Swift sources, SwiftPM dependencies, or Swift runtime linkage.

Measured against the previous Swift 1.3.8 build on the same Apple Silicon Mac:

- **Smaller app bundle**: about **4.8 MB** vs **5.2 MB** (~6% smaller, Sparkle framework included)
- **Lower idle memory**: about **75–78 MB RSS** vs **90–98 MB RSS** (~16–23% less) while idle in the menu bar

The standalone `magsleep-helper` binary is larger in the Blood build (~604 KB vs ~364 KB), so the size saving comes from the app bundle and runtime footprint rather than the helper executable itself.

## Requirements

- Apple Silicon MacBook with **MagSafe 3** (2021 or later MacBook Pro / Air)
- A MagSafe cable with an LED
- macOS 15 Sequoia or later
- Admin password once (to install the privileged helper)

Intel Macs are not supported.

## How to install

### From a DMG

1. Download the latest MagSleep DMG from the [Releases](https://github.com/realAbitbol/MagSleep/releases) page.
2. Open the DMG and drag **MagSleep** into **Applications**.
3. Launch MagSleep. Because the helper is not installed yet, it opens the **Welcome to MagSleep** onboarding window: pick **Sleep Mode** or **Always Off**, optionally enable **Launch at Login**, then click **Install & Start** (asks for your admin password once).
4. After installation the app stays in the menu bar; you can change mode, toggle **Night Schedule**, or enable **Disabled** from the menu bar icon at any time. Clicking **Sleep Mode** or **Always Off** in the menu before the helper is installed only opens onboarding — it does not install directly, and **Disabled** is not offered there.

> [!IMPORTANT]
> MagSleep is **ad-hoc signed, not notarized** (notarization requires a paid Apple Developer Program membership). macOS therefore quarantines the downloaded app, and Gatekeeper may block the first launch. This is expected — unblock it with one of the methods below.

#### If Gatekeeper blocks the app or the DMG

When you first try to open a downloaded MagSleep, macOS may show one of these dialogs:

- *"MagSleep cannot be opened because the developer cannot be verified."*
- *"MagSleep cannot be opened because it is not from an identified developer."*
- *"MagSleep-1.0.X.dmg cannot be opened because it was not downloaded from the App Store."*

Try these in order — stop as soon as one works:

**Method A — right-click → Open (easiest)**
1. Open **Finder** and go to **Applications**.
2. **Right-click** (or Control-click) **MagSleep**, then choose **Open**.
3. Click **Open** in the confirmation dialog.
4. MagSleep launches and is allowed to open from then on.

**Method B — System Settings → Open Anyway**
1. After a first blocked attempt, open **System Settings → Privacy & Security**.
2. Scroll down to the **Security** section.
3. Next to *"MagSleep was blocked from use…"* click **Open Anyway** and confirm with Touch ID or your password.

**Method C — the DMG itself won't open**
If the error happens while opening the DMG, unblock the DMG file first, then open it again:

```bash
xattr -d com.apple.quarantine ~/Downloads/MagSleep-1.4.6.dmg
```

**Method D — remove the quarantine flag (most reliable)**
If the app was already copied into Applications, remove the quarantine flag directly:

```bash
xattr -dr com.apple.quarantine /Applications/MagSleep.app
```

Then launch MagSleep normally. To confirm it's unblocked:

```bash
xattr -l /Applications/MagSleep.app | grep quarantine
```

No output means the flag is gone and Gatekeeper will no longer block it.

> [!NOTE]
> - Removing the quarantine flag is safe: MagSleep is open source and built locally from this repository.
> - Gatekeeper exceptions work best when the app lives in `/Applications`. If it still won't open, move it there and retry Method A or B.

## How to use

1. On first launch, MagSleep opens the **Welcome to MagSleep** onboarding window (also opened if you click **Sleep Mode** or **Always Off** in the menu before the helper is installed). Choose **Sleep Mode** or **Always Off**, optionally enable **Launch at Login**, then click **Install & Start** to install the root helper and enter your admin password once. **Disabled** is not offered in onboarding; it becomes available from the menu once the helper is installed.
2. After installation, click the menu bar icon and choose a mode at any time:
   - **Sleep Mode** — LED off while the Mac sleeps, restored to macOS on wake (recommended)
   - **Always Off** — LED stays off at all times
   - **Disabled** — hand the LED back to macOS entirely
3. Optionally enable **Launch at Login** from the menu so MagSleep starts automatically.

That's it. Sleep and wake are handled automatically — the helper keeps running even if you quit the menu bar app, as long as it stays enabled.

### Menu reference

| Item | Action |
|------|--------|
| **Sleep Mode** | LED off while the Mac sleeps, restored to macOS on wake |
| **Always Off** | LED stays off at all times (re-asserted even after plug-in/unplug) |
| **Disabled** | Hand the LED back to macOS entirely |
| **Night Schedule** | Keep the LED off from sunset to sunrise (dimmed while the helper is not running or is disabled) |
| **Launch at Login** | Start MagSleep when you log in |
| **Check for Updates…** | Check for app updates via Sparkle (also checked automatically twice a day); disabled when the updater cannot start |
| **Update Helper…** | Shown only when the installed helper differs from the helper bundled with this app; reinstalls it with an admin prompt |
| **Report a Problem** | Open the GitHub issue tracker with your app version + helper revision pre-filled |
| **Buy me a coffee** | [ko-fi.com/realabitbol](https://ko-fi.com/realabitbol) |
| **Uninstall MagSleep…** | Full cleanup, then quit |
| **About MagSleep…** | App version and helper status |
| **Quit MagSleep** | Quit the menu bar UI (the helper keeps running if enabled) |

When the installed helper is outdated, the menu-bar icon switches to a download arrow with the tooltip **Helper update available**, and the **Update Helper…** item appears in the menu. Night Schedule and mode changes are disabled while an install/reconnect is in progress; **Check for Updates…** is disabled with an explanatory tooltip if the Sparkle updater failed to start.

## Automation

MagSleep is scriptable from **AppleScript** — it goes through the same socket requests as the menu items, so no helper reinstall is involved.

**AppleScript** (e.g. in Script Editor):

```applescript
tell application "MagSleep"
    set led mode "alwaysOff"   -- "sleep" | "alwaysOff" | "disabled"
    turn LED off
    turn LED on
    get led status
    get led status details
end tell
```

`get led status` returns a short human-readable sentence from a live socket probe at query time. `get led status details` is an additive structured record with these fields:

| Field | Meaning |
|-------|---------|
| `installed` | Whether the privileged helper is installed |
| `running` | Whether the helper daemon answered at query time |
| `enabled` | Whether MagSleep is enabled |
| `mode` | Active mode: `sleep` or `alwaysOff` |
| `nightSchedule` | Whether the night schedule is enabled |
| `helperUpToDate` | Whether the installed helper matches the bundled one (omitted when no helper is installed, and while an installed helper's comparison is still pending; once complete, queries report the boolean) |

## How to update

- **Automatic**: Sparkle checks the appcast every 12 hours and offers new app versions when one is available.
- **Manual**: click **Check for Updates…** in the menu bar to check right now.
- App updates are downloaded and installed **in-place by Sparkle** (no DMG, no need to reinstall), then the app relaunches.
- If the helper itself changed, MagSleep shows an **Update Helper…** menu item (and a launch prompt) because updating the helper needs your admin password once.
- If you ever reinstall from a fresh DMG instead, macOS may block it again — see the Gatekeeper guide in *How to install* above.

## How to uninstall

**From the app:** **Uninstall MagSleep…** → confirm → admin password.

That restores macOS LED control, unloads and deletes the helper and LaunchDaemon, turns off Launch at Login, and quits. Delete `MagSleep.app` afterwards if you want.

**From the terminal:**

```bash
sudo launchctl bootout system/com.magsleep.helper 2>/dev/null || true
sudo /Library/PrivilegedHelperTools/com.magsleep.helper --reset 2>/dev/null || true
sudo rm -f /Library/PrivilegedHelperTools/com.magsleep.helper
sudo rm -f /Library/LaunchDaemons/com.magsleep.helper.plist
sudo rm -f /var/run/magsleep.sock
sudo rm -rf /Library/Preferences/MagSleep
sudo rm -rf /Library/Logs/MagSleep
sudo rm -rf /tmp/magsleep
```

## Support ☕

If MagSleep keeps your nights a little darker, you can [buy me a coffee](https://ko-fi.com/realabitbol).

## Contributing

Bug reports, fixes, tests, documentation, AppleScript feedback, and
accessibility reports are welcome.

- Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.
- Use the issue templates for reproducible bugs and feature requests.
- Report security issues privately through [SECURITY.md](SECURITY.md), never in a public issue.
- Participation is governed by our [Code of Conduct](CODE_OF_CONDUCT.md).
- See [ACCESSIBILITY.md](ACCESSIBILITY.md) for current accessibility support, known limitations, and how to report barriers.

---

# For developers

> MagSleep is written in **Blood 0.0.25** (workspace `workspace.blood`; packages under `blood/`). There are no Swift or SwiftPM sources. The app is an AppKit menu bar app using Objective-C runtime bindings; Sparkle is runtime-loaded from `Contents/Frameworks/Sparkle.framework`; the app icon is the static `packaging/AppIcon.icns`.

## Building from source

Building requires **Blood 0.0.25** (`$HOME/.blood/bin/blood`) and Clang 16+ (Xcode Command Line Tools). Sparkle 2.10.0 is fetched into `.build/sparkle/` by `scripts/fetch-sparkle.sh` (SHA-256 pinned) and loaded at runtime from the app's `Contents/Frameworks`.

```bash
git clone <repo-url>
cd MagSleep
make app VERSION=1.4.6    # build dist/MagSleep.app
make install              # copy the built app to /Applications
# or
make dmg VERSION=1.4.6    # dist/MagSleep-1.4.6.dmg
```

## Build targets

| Command | Result |
|---------|--------|
| `make app VERSION=x.y.z` | Build `dist/MagSleep.app` with that version |
| `make dmg VERSION=x.y.z` | `dist/MagSleep-<version>.dmg` |
| `make install` | Copy `dist/MagSleep.app` to `/Applications` (replacing any existing app; requires write access to `/Applications`). If the app already exists it is copied as-is and `VERSION` is ignored; if it is missing, the prerequisite build runs with the given/default `VERSION`. Copies the app only — it does not install or update the helper |
| `make run` | Open `dist/MagSleep.app`, building it only if it does not exist yet |
| `make test` | Run `blood test` (Blood core + app + helper test suites) |
| `make lint` | Run `blood check` + `blood lint` (also runs in the git pre-commit hook) |
| `make doctor` | Read-only support diagnostic (no sudo, no admin prompt): app/helper status and hashes, launchd job, socket, config, xattrs, codesign; prints OK/WARN/FAIL per check and exits 1 only on FAIL |
| `make install-hooks` | Install the git pre-commit hook (`blood check`, `blood lint`, `blood test`, arm64 builds) |
| `make notarize` | Sign + notarize with a Developer ID cert if present (skips gracefully without one) |
| `make release VERSION=x.y.z` | **CI-only release driver**: validate changelog, bump version refs, commit, tag `vx.y.z`, push — CI builds + publishes (no local build) |
| `make clean` | Remove `.build` and `dist` |

The app version is written to the app's `Info.plist`; `CFBundleVersion` is a deterministic 14-digit UTC timestamp (seconds resolution) derived from HEAD's commit timestamp (or `SOURCE_DATE_EPOCH`), and `build-info.json` records the commit as `<sha>-dirty` when the tracked tree has uncommitted changes. The **helper revision** (last commit touching helper-affecting code: `blood/helper`, `blood/core`, `packaging/com.magsleep.helper.plist`, `scripts/install-helper.sh`, or `scripts/uninstall-helper.sh`) is embedded as `helper-revision.txt`; `build-app.sh` also embeds `helper-cdhash.txt` and `helper-plist-sha256.txt`, and `install-helper.sh` verifies staged copies, re-signs at the final path, and rolls back on bootstrap failure. On launch the app compares **content hashes** of the installed and bundled helper binaries first (a signing-independent Mach-O hash, so identical code hashes equally even across codesign versions) and falls back to comparing the recorded revision only when either binary cannot be read. A mismatch shows the launch prompt and the **Update Helper…** menu item — so an unchanged helper is not reinstalled on a plain app update.

## Release process

**Releases are CI-only.** Every published DMG is built from scratch on a GitHub Actions runner — never on a maintainer's machine — so a published DMG is provably GitHub-built. To release:

1. Write the released version's non-empty `## [x.y.z]` section in `CHANGELOG.md` and **commit it** along with every other change. `make release` refuses a dirty working tree (staged, unstaged, or untracked files), so the release must be reproducible from the pushed commit.
2. `make release VERSION=x.y.z` — checks the tree is clean and the tag does not already exist locally or on `origin`, validates the changelog section, bumps the README/Makefile version references, commits `Release vx.y.z`, creates the tag, and pushes branch + tag. That's all that happens locally.
3. The `.github/workflows/release.yml` workflow (triggered by the tag push, serialized by a repository-wide `concurrency` group) runs tests, builds the app twice from clean state and compares the payload for reproducibility, checks that the built `CFBundleVersion` is strictly greater than the newest `sparkle:version` in the appcast, builds the DMG + Sparkle ZIP and an SPDX SBOM, VirusTotal-scans the DMG, signs `appcast/appcast.xml` with the Sparkle EdDSA key (seeding the feed from `origin/master`'s appcast so prior entries are kept), **attests the DMG + ZIP + SBOM** (Sigstore provenance — verify with `gh attestation verify MagSleep-x.y.z.dmg --owner realAbitbol`), publishes the GitHub Release, and commits the signed appcast plus the VirusTotal proof. If a release exists but the feed commit failed, a separate repair path re-signs and commits the feed without rebuilding.

The workflow needs two **repo secrets** (`gh secret set`): `VIRUSTOTAL_API_KEY` (VirusTotal scan) and `SPARKLE_EDDSA_KEY` (the 44-char base64 Sparkle EdDSA private key, from the login keychain under service `https://sparkle-project.org`). Repository rulesets protect `v*` tags and `master` against deletion/force-push, and secret-bearing release jobs (`scan`, `sign`, `repair-sign`) use the `release` environment with required reviewer approval; `preflight` runs without secrets; `gate` verifies the tag is reachable from `master` and that sensitive release paths match `master` before any secret-bearing job can run. Toolchain installs are pinned by commit and SHA-256, and feed repair requires a verified GitHub build attestation.

## Notarization & distribution

MagSleep is **ad-hoc signed**, not notarized: notarization requires an Apple Developer Program membership (paid, \$99/yr) and a Developer ID certificate. Because of this, DMGs downloaded from the internet may be blocked by Gatekeeper — prefer building from source (`make app` + `make install`), which produces a locally-built app with no quarantine flag.

If you ever join the Apple Developer Program, `make notarize` signs with your Developer ID certificate, submits for notarization, and staples the ticket. Without a certificate it prints guidance and exits 0.

## How it works

```text
Mac goes to sleep  →  helper writes ACLC = 1  →  MagSafe LED off
Mac wakes up       →  helper writes ACLC = 0  →  macOS controls the LED again
```

MagSleep is a lightweight AppKit menu bar app plus a privileged LaunchDaemon. The daemon serves app requests over a unix socket (`/var/run/magsleep.sock`, request/ack, no socket polling), listens for system sleep/wake (`IORegisterForSystemPower`), re-asserts the active LED mode every 3 seconds so **Always Off** stays off even when you plug in or unplug the charger, and runs a 1-second display check. It writes the MagSafe LED SMC key `ACLC`; root is required for SMC writes, which is why the first mode selection asks for your password once. While Disabled, the daemon avoids periodic SMC writes and retries a failed restore-to-system transition.

**Display-off detection (Sleep Mode):** the LED turns off when the Mac sleeps **or** when the displays sleep. On Apple Silicon the daemon polls the built-in panel's brightness (`IOMobileFramebuffer`, `IOMFBBrightnessLevel`) once per second: zero means displays asleep, nonzero means awake. External display brightness is ignored because external framebuffer shims keep a nonzero `IOMFBBrightnessLevel` registry value during display sleep, so they cannot signal sleep. With the lid closed on an external display (clamshell), the internal panel is off by definition, so the daemon treats the reading as unknown and does not auto-detect external-only display sleep; full system sleep still turns the LED off normally.

| `ACLC` | Meaning |
|--------|---------|
| `0` | System control (amber / green as usual) |
| `1` | Off |
| `3` | Green |
| `4` | Amber |

MagSafe LED control is undocumented. A macOS or firmware update may change or break it.

## Logs

- App operation failures/cancellations and Sparkle load failures: `~/Library/Logs/MagSleep/app.log` (64 KiB tail cap)
- Helper daemon output: `/Library/Logs/MagSleep/helper.log`

## Tests

`make test` runs `blood test` over the workspace (74 tests: 55 in `blood/core`, 11 in `blood/app`, 7 in `blood/helper`, 1 in `blood/tools/verify-key`): request → config transitions, config decoding/fallback and safe atomic writes, LED target logic, the pure daemon LED state machine and watchdog self-heal, display-power state parsing and clamshell rules, SMC layout/offset assertions/constants, socket protocol round-trips and escaping, socket framing/peer authorization/path ownership, the `HelperConnection` client, live socket-server integration (responder-none daemon path, idle sweep, restart, client cap), bounded subprocess execution/truncation/partial-timeout output, Unix socket helpers, Mach-O content hashing (thin + fat 32/64-bit, big-endian headers, real `lipo` fixture), helper version comparison and content-hash-first lifecycle precedence, sun-schedule/night-window freshness/timestamp logic, helper status/wake-buffer/config-persistence/sun-fetch/CoreGraphics tests, app state/status/menu/cancellation/AppleScript-record tests, and the RFC 8032 verify-key vector. App/helper are checked with `blood check blood/app`, `blood check blood/helper`, and `blood build ... --target macos-arm64`.
