VERSION ?= 1.5.7

APP = dist/MagSleep.app

.PHONY: app dmg install run clean test notarize release lint install-hooks doctor

app:
	scripts/build-app.sh $(VERSION)

dmg: app
	scripts/build-dmg.sh $(VERSION)

# install and run reuse an existing dist/MagSleep.app and do NOT rebuild it, so
# the version produced by `make app VERSION=x` is never silently overwritten by
# the default VERSION. If dist/MagSleep.app is missing, the $(APP) prerequisite
# builds it with the given/default VERSION. Run `make app VERSION=x` first.
install: $(APP)
	rm -rf /Applications/MagSleep.app
	cp -R $(APP) /Applications/MagSleep.app
	@echo "installed to /Applications/MagSleep.app"

run: $(APP)
	open $(APP)

# Builds the app only when dist/MagSleep.app is missing (first build).
$(APP):
	scripts/build-app.sh $(VERSION)

clean:
	rm -rf .build dist

test:
	blood test

# Read-only local diagnostic (no sudo, no admin prompts): app/helper hashes and
# revisions, launchd state, socket, config, xattrs, codesign. Exits 1 on FAIL.
doctor:
	scripts/doctor.sh

# Blood check + lint (the same checks the pre-commit hook runs).
lint:
	blood check
	blood lint

# Point git at the tracked hooks directory (no copying; every clone gets it);
# the hook itself runs the checks when a commit is made.
install-hooks:
	git config core.hooksPath scripts/git-hooks
	@echo "installed git hooks from scripts/git-hooks"

# Notarizes dist/MagSleep.app — requires a Developer ID cert (paid membership).
# Without one it prints guidance and exits 0.
notarize: $(APP)
	scripts/notarize.sh

# CI-only release driver: validates the changelog, bumps the README/Makefile
# version references, commits, tags vX.Y.Z, and pushes — the GitHub Actions
# workflow (.github/workflows/release.yml) then builds from scratch on a
# runner, VirusTotal-scans, signs the appcast, attests, and publishes. No
# local build or publish ever happens (see scripts/release.sh).
release:
	scripts/release.sh $(VERSION)
