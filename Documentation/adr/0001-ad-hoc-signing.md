# ADR 0001: Ad-hoc signing, notarization assumption, and Sparkle update trust

- Status: Accepted
- Date: 2026-12-28

## Context

MagSleep ships an app and a privileged LaunchDaemon (`com.magsleep.helper`) built from an open-source
SwiftPM package by maintainers without a paid Apple Developer Program membership. Distributing a
Developer ID-signed and notarized app is not available in that setup.

Every build is instead ad-hoc signed (`codesign --force --sign -`): the app bundle, its embedded
helper, and the helper binary copied into `/Library/PrivilegedHelperTools/` (re-signed in place by
`install-helper.sh`). macOS therefore has no trusted team identity or notarization ticket for the
app; Gatekeeper and AMFI apply the untrusted-developer policy to downloads.

Updates are delivered in place by Sparkle. The update feed (`appcast/appcast.xml`, served from
GitHub raw) is signed with an EdDSA private key whose public key (`SUPublicEDKey`) is embedded in
`packaging/Info.plist`; CI holds the private key as `SPARKLE_EDDSA_KEY` and verifies that it derives
the embedded public key before signing (the Blood `magsleep.verify_key` tool (`blood/tools/verify-key`)). This is the app's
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
- The install-time integrity check verifies the enclosing bundle's seal and the bundled helper's
  cdhash pin (`helper-cdhash.txt`). Both the pin and the check are fail-closed: a missing, empty, or
  malformed pin refuses the build/install instead of silently skipping verification.
- README documents the Gatekeeper/quarantine workarounds (right-click Open, Open Anyway, or
  `xattr -d com.apple.quarantine`), and `make doctor` reports quarantine/provenance xattrs and
  codesign verification so support can diagnose a blocked or rejected build without guesswork.

## Costs and consequences

- **Gatekeeper friction:** downloaded DMGs/apps are not notarized and can be blocked on first launch;
  users must use the README's unblock steps (or build from source). Removing quarantine is required
  for the app to launch normally on first run.
- **No stable code-signing identity:** macOS TCC and Keychain ACLs record ad-hoc identities by
  cdhash, which changes on every build. Accessibility-based features (e.g. the removed Notification
  Blink) cannot keep a grant across updates, and any future feature depending on a trusted identity
  will need Developer ID signing rather than a workaround.
- **Install-time pin is self-referential:** `helper-cdhash.txt` lives inside the same bundle it
  validates. The check catches partial tampering (a swapped binary with a stale pin) but not a
  wholesale replacement of the bundle (replacement binary + refreshed pin + re-signed ad-hoc).
  Writing to `/Applications` and completing an admin-prompted install already require root, so this
  is defence-in-depth against a mis-shipped bundle, not a privilege boundary. A real boundary needs a
  Developer ID signature with a pinned team identifier or a trust anchor stored outside the bundle
  (root-owned config dir). SECURITY.md states this limit explicitly.
- **Update trust rests on one EdDSA key:** if `SPARKLE_EDDSA_KEY` leaks, an attacker can sign an
  update every installed MagSleep accepts; the remedy is rotating the key and shipping a new
  public key in a release. Key verification in CI, step-scoped secrets, and never writing the key to
  disk (`--ed-key-file -`) mitigate this.
- **Release provenance:** because an ad-hoc signature cannot prove who built the app, published
  artifacts are anchored by GitHub Actions builds, reproducible `.app` payload verification, and
  Sigstore attestations (`gh attestation verify ... --owner realAbitbol`).

## What a Developer ID would unlock

A paid Apple Developer Program membership (Developer ID Application certificate, \$99/yr) would allow:

- Developer ID signing + notarization + stapling, removing Gatekeeper friction and the README
  unblock steps.
- Stable designated requirements / team identifier for TCC, Keychain, and LaunchServices trust, so
  permissions and login items survive updates and can be pinned.
- A meaningful install-time trust anchor (pinned Team ID for the helper) that closes the
  self-referential pin gap documented above.
- Optional `notarytool` submission in CI instead of the local-only `make notarize` path.

## References

- `README.md` (Gatekeeper guide, build/release process)
- `SECURITY.md` (security model and install-time integrity limits)
- `scripts/build-app.sh`, `scripts/install-helper.sh`, `scripts/notarize.sh`, `scripts/sign-appcast.sh`
- `packaging/Info.plist` (`SUPublicEDKey`)
- `.github/workflows/release.yml`
