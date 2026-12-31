# MagSleep Accessibility

MagSleep aims to be usable by people with a wide range of abilities. This page
describes the current accessibility support, known limitations, and how to
report a barrier.

## Commitment

Accessibility is treated as part of the product, not an optional extra. The app
is a native AppKit menu-bar app, and the goal is to keep its menus, agent
notifications window, alerts, AppleScript interface, and documentation
understandable and operable with Apple's built-in accessibility features. We
welcome corrections that make this page or the app more accurate.

## Supported environment

- macOS 15 or later on Apple Silicon
- Native AppKit menu-bar menu and agent notifications window (standard AppKit
  buttons, labels, menus, checkmarks, and alerts)
- AppleScript automation (`get led status` and `get led status details`) for
  scripted or assistive workflows
- System appearance, Increase Contrast, and Reduce Motion settings are
  respected through standard AppKit controls
- Documentation is Markdown with text descriptions and alt text for images

## Known limitations

- A formal VoiceOver audit of every flow (menu navigation, installer prompts,
  alerts, and update dialogs) has not been completed yet.
- The agent notifications window currently uses fixed geometry. Dynamic text
  sizing and full keyboard focus-order verification with assistive
  technologies are still pending.
- The menu-bar item and status changes (for example, the helper-update arrow)
  depend on the macOS menu bar. If the menu bar is hidden or the item is
  occluded by the notch or other menu bar extras, reveal it or use AppleScript.
- The MagSafe LED itself is a physical light. MagSleep also exposes the mode
  state in menu checkmarks, tooltips, the menu-bar icon, and `get led status
  details`, but it does not provide audio or haptic feedback. The About dialog
  reports the app version and whether the installed helper is up to date.
- The user interface is currently English-only.
- The app requires a MagSafe 3 Apple Silicon MacBook and macOS 15 or later;
  older hardware is not supported.

## Reporting an accessibility barrier

Please report accessibility problems through the repository's **bug report**
issue template and select **Accessibility** as the area. Include:

- the MagSleep version and macOS version
- the accessibility setting or assistive technology involved (for example
  VoiceOver, Full Keyboard Access, Increase Contrast, or a screen magnifier)
- what you tried to do, what happened, and what you expected instead
- whether the problem blocks the workflow completely or is a nuisance

If GitHub's public issue form is not usable for you, you may contact the
maintainer through GitHub at [@realAbitbol](https://github.com/realAbitbol) and
ask for another reporting channel. Please report security vulnerabilities
privately through [SECURITY.md](SECURITY.md), not in a public issue.
