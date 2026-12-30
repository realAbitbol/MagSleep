<div align="center">

<img width="300" height="300" alt="MagSleep" src="https://github.com/user-attachments/assets/be61ac1c-3fd5-48c2-9749-7b62d5d10916" />

# MagSleep

A tiny macOS menu bar app that turns off your MagSafe LED when the MacBook sleeps, and hands it back to macOS when it wakes.
Or to turn it off completely.

Perfect for a dark bedroom: no green/amber glow from the charger while you sleep.

![Platform](https://img.shields.io/badge/macOS-15%2B-blue)
![Arch](https://img.shields.io/badge/Apple%20Silicon-arm64-black)
![Language](https://img.shields.io/badge/Blood-0.0.28-orange)
![License](https://img.shields.io/badge/personal%20use-welcome-lightgrey)

<!-- VT_BADGE -->
[![VirusTotal](https://img.shields.io/badge/VirusTotal-1%20malicious%2F74-4c1?logo=virustotal)](https://www.virustotal.com/gui/file/0bc2f1e6b3976779a880714fa29e83909f176110fb94913f365756364eca8fa9/detection)
<!-- /VT_BADGE -->

</div>

<div align="center">
<img width="440" height="524" alt="MagSleep menu bar menu showing Sleep Mode, Night Schedule, Always Off, Launch at Login, Check for Updates, Set agent notifications, Uninstall MagSleep, Buy me a coffee, About MagSleep, and Quit MagSleep" src="Documentation/menu.png" />
</div>

## Features

- **Sleep Mode** — exclusive mode: LED off while the Mac sleeps or the display sleeps, restored to macOS on wake
- **Night Schedule** — exclusive mode: LED off from sunset to sunrise; macOS control during the day
- **Always Off** — exclusive mode: keeps the LED off at all times
- **Dormant when unplugged** — if the MagSafe cable is disconnected (including at launch), MagSleep shows a dormant status, skips LED writes, and resumes the selected mode when reconnected
- **Launch at Login** — starts MagSleep automatically when you log in
- **In-app updates** — Sparkle 2.10.0 loaded at runtime; checks twice a day and installs in place
- **Quit restores the LED** — quitting suspends control and returns the LED to macOS; reopening resumes the selected mode
- **Agent notifications** — AI agents can signal you through the MagSafe LED: amber blink for "needs input" and a 5-second green blink for "done"; use **Set agent notifications** in the menu to copy setup instructions for your agent

## Requirements

- Apple Silicon MacBook with **MagSafe 3** (2021 or later MacBook Pro / Air)
- A MagSafe cable with an LED
- macOS 15 Sequoia or later
- Admin password once (to install the privileged helper)

Intel Macs are not supported.

## Install

1. Download the latest DMG from [Releases](https://github.com/realAbitbol/MagSleep/releases) and drag **MagSleep** into **Applications**.
2. Launch MagSleep, pick **Sleep Mode** or **Always Off** in onboarding, optionally enable **Launch at Login**, then click **Install & Start**.
3. After installation, use the menu bar icon to switch between **Sleep Mode**, **Night Schedule**, and **Always Off**.

MagSleep is ad-hoc signed, so macOS may quarantine the downloaded app on first launch. See [Installation](Documentation/INSTALL.md) for the Gatekeeper/quarantine steps, updating, and uninstallation.

## Documentation

- [Installation, Gatekeeper, updating, and uninstalling](Documentation/INSTALL.md)
- [Usage, menu reference, dormant state, and how it works](Documentation/USAGE.md)
- [AppleScript automation](Documentation/AUTOMATION.md)
- [Agent notifications and integration instructions](Documentation/AGENT_SIGNALS.md) · [`agent_notifications.txt`](agent_notifications.txt)
- [Building, tests, logs, and diagnostics](Documentation/DEVELOPMENT.md)
- [Releasing and notarization](Documentation/RELEASING.md)
- [Architecture](ARCHITECTURE.md) · [Repository structure](STRUCTURE.md)
- [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Accessibility](ACCESSIBILITY.md) · [Changelog](CHANGELOG.md)

## Why Blood?

MagSleep is written in **Blood 0.0.28**: a native arm64 AppKit executable with direct Objective-C bindings and no Swift sources, SwiftPM dependencies, or Swift runtime linkage. Measured against the previous Swift 1.3.8 build on the same Apple Silicon Mac:

- **Smaller app bundle**: about **4.6 MB** vs **5.2 MB** (~11% smaller, Sparkle framework included; the optimized app binary is ~423 KB vs ~571 KB, and the helper ~372 KB vs ~384 KB)
- **Lower memory**: about **78–79 MB RSS** vs **90–98 MB RSS** (~13–20% less) while idle, with about **31 MB physical footprint** (RSS includes shared AppKit/Sparkle/Foundation pages; measured before the final LTO/size optimization, so the optimized build should be the same or slightly lower).

## Support and contributing

If MagSleep keeps your nights a little darker, you can [buy me a coffee](https://ko-fi.com/realabitbol).

Bug reports, fixes, tests, documentation, AppleScript feedback, and accessibility reports are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request, report security issues privately per [SECURITY.md](SECURITY.md), and follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## For developers

Building requires **Blood 0.0.28** (`$HOME/.blood/bin/blood`) and Clang 16+. Quick start:

```bash
make app VERSION=1.5.0    # build dist/MagSleep.app
make test                 # blood test
make lint                 # blood check + blood lint
```

Full build targets, provenance details, logs, and diagnostics are in [Documentation/DEVELOPMENT.md](Documentation/DEVELOPMENT.md). Release steps are in [Documentation/RELEASING.md](Documentation/RELEASING.md).
