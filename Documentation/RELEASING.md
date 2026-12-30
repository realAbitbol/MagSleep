## Release process

**Releases are CI-only.** Every published DMG is built from scratch on a GitHub Actions runner — never on a maintainer's machine — so a published DMG is provably GitHub-built. To release:

1. Write the released version's non-empty `## [x.y.z]` section in `CHANGELOG.md` and **commit it** along with every other change. `make release` refuses a dirty working tree (staged, unstaged, or untracked files), so the release must be reproducible from the pushed commit.
2. `make release VERSION=x.y.z` — checks the tree is clean and the tag does not already exist locally or on `origin`, validates the changelog section, bumps the version references in `README.md`, `Documentation/*.md`, and `Makefile`, commits `Release vx.y.z`, creates the tag, and pushes branch + tag. That's all that happens locally.
3. The `.github/workflows/release.yml` workflow (triggered by the tag push, serialized by a repository-wide `concurrency` group) runs `gate`, `preflight`, tests, builds the app twice from clean state and compares the payload for reproducibility, checks that the built `CFBundleVersion` is strictly greater than the newest `sparkle:version` in the appcast, builds the DMG + Sparkle ZIP and an SPDX SBOM, performs a best-effort VirusTotal scan, signs `appcast/appcast.xml` with the Sparkle EdDSA key (seeding the feed from `origin/master`'s appcast so prior entries are kept), **attests the DMG + ZIP + SBOM** (Sigstore provenance — verify with `gh attestation verify MagSleep-x.y.z.dmg --owner realAbitbol`), publishes the GitHub Release, and commits the signed appcast plus the VirusTotal proof. If a release run fails after publishing, the `repair-tools → repair-sign → repair-commit` path can re-sign and repair the feed from the retained build artifacts; feed repair requires a verified GitHub build attestation.

The workflow needs two **repo secrets** (`gh secret set`): `VIRUSTOTAL_API_KEY` (VirusTotal scan) and `SPARKLE_EDDSA_KEY` (the 44-char base64 Sparkle EdDSA private key, from the login keychain under service `https://sparkle-project.org`). Repository rulesets protect `v*` tags and `master` against deletion/force-push, and secret-bearing release jobs (`scan`, `sign`, `repair-sign`) use the `release` environment with required reviewer approval; `preflight` runs without secrets; `gate` verifies the tag is reachable from `master` and that sensitive release paths match `master` before any secret-bearing job can run. Toolchain installs are pinned by commit and SHA-256, and feed repair requires a verified GitHub build attestation.

**VirusTotal** is best-effort and never blocks publishing: the scan job always exits 0, failed/skipped scans are recorded in the release notes/changelog, and the README badge links to the current released DMG scan result.

## Notarization & distribution

MagSleep is **ad-hoc signed**, not notarized: notarization requires an Apple Developer Program membership (paid, \$99/yr) and a Developer ID certificate. Because of this, DMGs downloaded from the internet may be blocked by Gatekeeper — prefer building from source (`make app` + `make install`), which produces a locally-built app with no quarantine flag.

If you ever join the Apple Developer Program, `make notarize` signs with your Developer ID certificate, submits for notarization, and staples the ticket. Without a certificate it prints guidance and exits 0.
