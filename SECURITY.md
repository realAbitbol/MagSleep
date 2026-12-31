# Security Policy

## Supported Versions

Security updates are provided only for the latest stable release of MagSleep.

| Version | Supported |
| ------- | --------- |
| Latest stable release | ✅ |
| Previous releases | ❌ |
| Development / pre-release builds | ❌ |

We strongly recommend updating to the latest version before reporting a security issue, as the vulnerability may already have been resolved.

---

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues, discussions, pull requests, or social media.**

Instead, report vulnerabilities privately by:

- Opening a **Private Vulnerability Report** through GitHub Security Advisories

Please include as much information as possible about the issue:

- the MagSleep version (**About MagSleep…**) and your macOS version
- whether the helper is installed and whether it is running (the menu-bar icon, `get led status`, or **About MagSleep…** helper status)
- the steps to reproduce, and what you expected instead
- relevant log lines:
  - app operations/errors: `~/Library/Logs/MagSleep/app.log`
  - helper daemon: `/Library/Logs/MagSleep/helper.log` (use `tail -n 200` or `log show` for launchd/system messages)

We aim to acknowledge a report within a few days. Only the latest stable release
is supported, so please reproduce on the current version first.

---

## Security model

Several properties are deliberate and worth understanding before reporting:

- **Two processes.** An unprivileged menu bar app plus a root LaunchDaemon
  (`com.magsleep.helper`). The app performs only a read-only AppleSMC
  capability probe at launch; all SMC writes and privileged paths belong to the
  helper. Installing or updating the helper runs a bundled script as root
  through the system administrator prompt, with a sanitized environment and
  root-owned staging.
- **Local IPC trust boundary.** The daemon listens on `/var/run/magsleep.sock`
  (mode `0666`). That mode is deliberate — it lets the app connect — and
  authorization is decided per request by comparing the peer's uid
  (`getpeereid`) against the current console user, failing closed when that
  cannot be determined. Anything already running as the console user can
  therefore change the LED mode; that is the intended boundary.
- **Root is required for SMC writes**, which is why the helper exists.
- **Ad-hoc signing, not notarized.** There is no Apple Developer ID; updates are
  trusted through Sparkle's EdDSA signature (public key embedded in the app)
  rather than a code-signing identity. See the [Gatekeeper guide](Documentation/INSTALL.md#if-gatekeeper-blocks-the-app-or-the-dmg).
- **Release secrets require protected refs.** Repository rulesets protect
  `master` and `v*` against deletion/force-push. The workflow gate verifies tag
  ancestry and sensitive-path equality with `master`; secret-bearing jobs
  (`scan`, `sign`, `repair-sign`) use the `release` environment with required
  reviewer `realAbitbol`, and `preflight` runs without secrets.
- **No telemetry.** MagSleep collects and sends nothing; the only network
  activity is the update check and links you open.

### Install-time integrity check, and its limits

`install-helper.sh` runs under a cleaned environment (`env -i` with a fixed
`PATH`), serializes with a `/var/run/magsleep-install.lock` directory lock, and verifies before modifying
the installed helper that (1) the enclosing app bundle passes
`codesign --verify --deep --strict`, (2) the bundled helper's cdhash matches the
pin recorded at build time (`helper-cdhash.txt`), and (3) the LaunchDaemon plist
matches `helper-plist-sha256.txt`. It then copies both files into a root-owned
staging directory, verifies the staged copies, re-signs the binary at its final
path, and rolls back to the previous binary/plist if launchd rejects the new
job. The lock directory under `/var/run` is the only pre-verification write.

This catches **partial** tampering — a swapped binary/plist that leaves a pin
stale — and closes the verify-then-copy TOCTOU window. It cannot catch a
**wholesale** replacement of the bundle (replace the binary, refresh the pins,
re-sign ad-hoc), because the pins live inside the bundle it validates, and the
root-executed script itself comes from the same writable bundle. Also,
`/Applications` is normally writable by members of the admin group, not only by
root. Closing the remaining gap properly needs a Developer ID signature with a
pinned team identifier and a privileged install path such as `SMJobBless` or a
root-owned bootstrap; the current design is defence-in-depth against a
mis-shipped bundle, not a boundary against an attacker who already controls the
console/admin account.

## Out of scope

- An attacker who can already run code as your user (the IPC trust boundary) or
  who already has root.
- Gatekeeper/quarantine friction on first install — documented in [Documentation/INSTALL.md](Documentation/INSTALL.md),
  not a vulnerability.
- The MagSafe LED itself: `ACLC` is an undocumented SMC key, so a firmware or
  macOS change that breaks it is a bug to report on GitHub, not a security issue.
