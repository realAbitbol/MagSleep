## Summary

<!-- What problem does this solve, and what changed? -->

Closes #

## Type of change

- [ ] Bug fix
- [ ] Feature or behavior improvement
- [ ] Documentation only
- [ ] Build, packaging, CI, or scripts
- [ ] Refactor / tests (no intended behavior change)

## Scope and risk

- [ ] Changes privileged helper installation, uninstallation, or update flow
- [ ] Changes helper behavior, socket protocol, config, or SMC access
- [ ] Changes user-visible menu, onboarding, alert, AppleScript, or update behavior
- [ ] Changes accessibility behavior or `ACCESSIBILITY.md`
- [ ] Documentation updated where needed
- [ ] No release version bump or tag in this PR

## Verification

Run the checks that cover this change and paste any manual checks in the PR.

- [ ] `blood check`
- [ ] `blood lint`
- [ ] `blood test`
- [ ] `scripts/build-app.sh <version>` + `codesign --verify --deep --strict dist/MagSleep.app` (if app, helper, packaging, or scripts changed)
- [ ] `bash -n scripts/*.sh scripts/git-hooks/pre-commit` and `shellcheck -S warning scripts/*.sh scripts/git-hooks/pre-commit` (if scripts changed)
- [ ] `make doctor` or manual helper/LED verification (if helper, socket, config, or installer behavior changed)

## Notes for reviewers

<!-- Failure modes tested, rollback behavior, known limitations, follow-up items. -->
