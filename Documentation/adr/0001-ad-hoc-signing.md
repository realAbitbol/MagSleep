# ADR 0001: Ad-hoc signing, notarization assumption, and Sparkle update trust

- Status: Accepted
- Date: 2026-12-28

## Context

MagSleep ships an app and a privileged LaunchDaemon (`com.magsleep.helper`) built from the open-source
Blood workspace by maintainers without a paid Apple Developer Program membership. Distributing a
Developer ID-signed and notarized app is not available in that setup.

Every build is instead ad-hoc signed (`codesign --force --sign -`): the app bundle, its embedded
helper, and the helper binary copied into `/Library/PrivilegedHelperTools/` (re-signed in place by
`install-helper.sh`). macOS therefore has no trusted team identity or notarization ticket for the
app; Gatekeeper and AMFI apply the untrusted-developer policy to downloads.

Updates are delivered in place by Sparkle. The update feed (`appcast/appcast.xml`, served from
GitHub raw) is signed with an EdDSA private key whose public key (`SUPublicEDKey`) is embedded in
`packaging/Info.plist`; CI holds the private key as `SPARKLE_EDDSA_KEY` and verifies that it derives
the embedded public key before signing (`scripts/verify-sparkle-key.py` in CI; the Blood `magsleep.verify_key` tool in `blood/tools/verify-key` is used where Blood is available). This is the app's
update-trust anchor, independent of code signing.

## Decision

Keep ad-hoc signing and rely on Sparkle EdDSA signatures for update integrity. Do not assume
Developer ID or notarization is available:

- `make notarize` remains an optional path: it signs with a Developer ID certificate if one is
  present and submits a temporary ZIP of the app via `notarytool`, otherwise prints guidance and
  exits 0.
- Releases remain CI-only, built from scratch on a GitHub runner, VirusTotal-scanned, Sigstore-attested
  (DMG, ZIP, SBOM), and published with a Sparkle EdDSA-signed appcast. The
  `SPARKLE_EDDSA_KEY`/`VIRUSTOTAL_API_KEY` secrets are scoped to the jobs/steps that use them, and
  credential-free checkouts keep a default-deny token surface.
- The install-time integrity check verifies the enclosing bundle's seal, the bundled helper's
  cdhash pin (`helper-cdhash.txt`), and the LaunchDaemon plist SHA-256 pin
  (`helper-plist-sha256.txt`). Both pins and the check are fail-closed: a missing, empty, or
  malformed pin refuses the build/install instead of silently skipping verification. The installer
  runs with a sanitized environment, copies verified files to a root-owned staging directory,
  re-signs at the final path, and rolls back on bootstrap failure.
- `Documentation/INSTALL.md` documents the Gatekeeper/quarantine workarounds (right-click Open, Open Anyway, or
  `xattr -d com.apple.quarantine`), and `make doctor` reports quarantine/provenance xattrs and
  codesign verification so support can diagnose a blocked or rejected build without guesswork.

## Costs and consequences

- **Gatekeeper friction:** downloaded DMGs/apps are not notarized and can be blocked on first launch;
  users must use the install guide's unblock steps (or build from source). Removing quarantine is required
  for the app to launch normally on first run.
- **No stable code-signing identity:** macOS TCC and Keychain ACLs record ad-hoc identities by
  cdhash, which changes on every build. Accessibility-based features (e.g. the removed Notification
  Blink) cannot keep a grant across updates, and any future feature depending on a trusted identity
  will need Developer ID signing rather than a workaround.
- **Install-time pin is self-referential:** `helper-cdhash.txt` and
  `helper-plist-sha256.txt` live inside the same bundle they validate, and the root script itself is
  read from that bundle. The checks catch partial tampering and the verify-then-copy TOCTOU window,
  but not a wholesale replacement of the bundle (replacement binary + refreshed pins + re-signed
  ad-hoc). `/Applications` is normally writable by members of the admin group, not only root, so a
  local console-admin attacker can still replace the bundle before an admin-prompted install. The
  design is defence-in-depth against a mis-shipped bundle, not a privilege boundary against someone
  who already controls the console/admin account. A real boundary needs a Developer ID signature
  with a pinned team identifier and a privileged install path such as `SMJobBless` or a root-owned
  bootstrap. SECURITY.md states this limit explicitly.
- **Update trust rests on one EdDSA key:** if `SPARKLE_EDDSA_KEY` leaks, an attacker can sign an
  update every installed MagSleep accepts; the remedy is rotating the key and shipping a new
  public key in a release. Key verification in CI, step-scoped secrets, and never writing the key to
  disk (`--ed-key-file -`) mitigate this. Repository protection of `v*` tags and `master` is
  required so arbitrary tag code cannot reach secret-bearing steps; the workflow gate verifies tag
  ancestry and sensitive-path equality with `master`, and feed repair verifies build attestations.
- **Release provenance:** because an ad-hoc signature cannot prove who built the app, published
  artifacts are anchored by GitHub Actions builds, pinned Blood toolchain/installer checksums,
  reproducible `.app` payload verification, and Sigstore attestations (`gh attestation verify ...
  --owner realAbitbol`); tag-triggered jobs fail closed if tag ancestry or sensitive paths do not
  match protected `master`.

## What a Developer ID would unlock

A paid Apple Developer Program membership (Developer ID Application certificate, \$99/yr) would allow:

- Developer ID signing + notarization + stapling, removing Gatekeeper friction and the install
  unblock steps.
- Stable designated requirements / team identifier for TCC, Keychain, and LaunchServices trust, so
  permissions and login items survive updates and can be pinned.
- A meaningful install-time trust anchor (pinned Team ID for the helper) that closes the
  self-referential pin gap documented above.
- Optional `notarytool` submission in CI instead of the local-only `make notarize` path.

## References

- `Documentation/INSTALL.md` (Gatekeeper guide), `Documentation/DEVELOPMENT.md` and `Documentation/RELEASING.md` (build/release process)
- `SECURITY.md` (security model and install-time integrity limits)
- `scripts/build-app.sh`, `scripts/install-helper.sh`, `scripts/notarize.sh`, `scripts/sign-appcast.sh`
- `packaging/Info.plist` (`SUPublicEDKey`)
- `.github/workflows/release.yml`
