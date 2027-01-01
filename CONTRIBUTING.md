# Contributing to MagSleep

Thanks for helping improve MagSleep. Bug reports, fixes, tests, documentation,
AppleScript feedback, and accessibility reports are all welcome.

## Ground rules

- Be respectful and follow the [Code of Conduct](CODE_OF_CONDUCT.md).
- Report security vulnerabilities privately through [SECURITY.md](SECURITY.md),
  never in a public issue or pull request.
- Search existing issues and pull requests before opening a new one.
- Keep pull requests focused: one logical change per PR makes review and
  rollback simpler.
- Use the issue templates for bug reports and feature requests.

## Project constraints

- MagSleep is written in **Blood 0.0.30** (workspace `workspace.blood`). Do not
  add Swift, SwiftLint, Lethen, or SwiftPM sources or dependencies.
- The app is an arm64 AppKit menu-bar app with custom Objective-C bindings;
  the privileged helper is a root LaunchDaemon. Read
  [AGENTS.md](AGENTS.md), [ARCHITECTURE.md](ARCHITECTURE.md), and
  [STRUCTURE.md](STRUCTURE.md) before changing helper, socket, config, or
  Objective-C bridge behavior.
- Keep `std.Unsafe` confined to the platform boundary. Business logic,
  protocols, state machines, persistence, scheduling, and tests should stay
  safe Blood.
- Never weaken the helper install/update trust boundary, socket peer
  authorization, or secrets handling to make a test pass.
- UI changes should preserve keyboard and VoiceOver reachability; see
  [ACCESSIBILITY.md](ACCESSIBILITY.md).
- Do not commit build output (`dist/`, `.build/`) or generated binaries.
- Release versions, tags, and publishing are maintainer-managed. Do not bump
  version files, create tags, or run `make release` in a pull request.

## Development setup

Requirements:

- Apple Silicon Mac with a MagSafe 3 MacBook (needed to exercise the physical
  LED; unit tests and builds run without it)
- macOS 15 or later
- Xcode Command Line Tools (Apple Clang 17+ and macOS SDK tools such as `codesign`)
- [Blood 0.0.30](https://blood-lang.org/) on `PATH` (the Makefile assumes
  `$HOME/.blood/bin`; run `export PATH="$HOME/.blood/bin:$PATH"` after install)
- Optional: `shellcheck` for shell script changes

```bash
git clone https://github.com/realAbitbol/MagSleep.git
cd MagSleep
export PATH="$HOME/.blood/bin:$PATH"

make install-hooks   # optional: install the tracked pre-commit hook (checks run at commit time)
make test            # blood test
make lint            # blood check + blood lint
make app VERSION=1.5.7
codesign --verify --deep --strict dist/MagSleep.app
make doctor          # read-only local diagnostics; no sudo/admin prompt
```

`make test` is the primary test loop (`blood test`). Tests are normal Blood
`test` blocks in sibling `*_tests.blood` files, grouped by package
(`blood/core`, `blood/app`, `blood/helper`, `blood/agent`, `blood/tools/verify-key`). The
pre-commit hook runs `blood check`, `blood lint`, `blood test`, and builds the
arm64 app, helper, and agent CLI.

### Working on the app and helper

- `blood/app/` owns the AppKit menu bar UI, AppleScript handlers,
  Sparkle integration, and privileged script dispatch.
- `blood/helper/` owns the root LaunchDaemon: IOKit power/display events, SMC
  writes, socket requests, night-schedule worker, and log rotation.
- `blood/core/` owns shared config, socket protocol/framing, SMC access,
  Mach-O hashing, subprocess execution, and state machines.
- `scripts/install-helper.sh` and `scripts/uninstall-helper.sh` are privileged
  scripts; `scripts/uninstall-cleanup.sh` is the detached user cleanup launched
  after uninstall. Run `bash -n` and `shellcheck -S warning` on any shell
  change, and describe the failure/rollback behavior in your PR.
- Helper revisions are derived from commits touching helper-affecting paths;
  do not edit `helper-revision.txt` manually.
- Changes in user-visible behavior should update `README.md` and the relevant
  `Documentation/*.md` guide, and add a
  `CHANGELOG.md` entry under `Unreleased` if that section is present. Maintainers
  finalize release sections.

## Tests and verification

- Add a focused regression test for bug fixes and edge cases where practical.
  Tests must be deterministic, isolated, and safe in the full suite.
- Keep privileged operations, real admin prompts, and live AppKit/Sparkle UI
  out of `blood test`; cover them via script checks, `make doctor`, or manual
  verification notes in the PR.
- Before opening a PR, run the checks that cover your change:

```bash
blood check
blood lint
blood test
bash -n scripts/*.sh scripts/git-hooks/pre-commit
shellcheck -S warning scripts/*.sh scripts/git-hooks/pre-commit   # if installed
```

If you changed app/helper code or packaging, also build and verify the bundle:

```bash
scripts/build-app.sh 1.5.7
codesign --verify --deep --strict dist/MagSleep.app
```

If you changed helper, socket, config, or installer behavior, include the
manual verification you ran in the PR description (never paste passwords or
personal paths).

## Pull requests

- Fill out the PR template with the problem, the change, and the verification
  commands you ran.
- Keep commits clear and scoped; link related issues with `Closes #...`.
- Do not include secrets, API keys, personal logs, or private device data.
- Do not bump versions, edit release tags, or publish releases. Maintainers
  prepare releases from `master` through `make release` and the GitHub Actions
  release workflow.
- By contributing, you agree that your contributions are licensed under the
  repository's [MIT License](LICENSE).

## Reporting issues

Use the bug report template for reproducible problems. Include the MagSleep
version (from **About MagSleep…**), macOS version, whether the helper is
installed/running, reproduction steps, and relevant `make doctor` / log excerpts
with personal information removed. Use the feature request template for ideas.
Accessibility issues are bugs: follow [ACCESSIBILITY.md](ACCESSIBILITY.md).
