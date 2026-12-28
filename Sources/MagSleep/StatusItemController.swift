final class StatusItemController: NSObject, NSTextViewDelegate {
    private var menu: NSMenu?
    private let modeSleepItem = NSMenuItem()
    private let modeAlwaysOffItem = NSMenuItem()
    private let modeDisabledItem = NSMenuItem()

    private let launchAtLoginItem = NSMenuItem()
    private let nightScheduleItem = NSMenuItem()

        createMenu()
        // Chain the checks so prompts never overlap and each runs against
        // fresh state: install (onboarding window) → helper upgrade →
        // launch-at-login → recovery.
        checkInstall { [weak self] onboardingShown in
            self.checkUpgrade { [weak self] updated in
                let justManagedHelper = onboardingShown || updated
                // The onboarding window already asked about Launch at Login.
                if !onboardingShown {
                    self.checkLaunchAtLoginPrompt()
                self.checkDaemonRecovery(skip: justManagedHelper)
                // Reflect the persisted config immediately. When the helper is
                // installed and running, none of the checks above update the
                // menu, so the mode checkmarks would otherwise stay off until
                // the 15s fallback timer or the config-directory watch fires.
                self.updateMenuStates()
                // Sparkle manages automatic update checks (twice a day) on its
                // own schedule after start(); nothing to do at startup here.
        // confirmDaemonReachable).
        confirmDaemonReachable { [weak self] reachable in
            if reachable {
            } else {
                self.helper.enable { [weak self] _ in
                    self?.updateMenuStates()
    /// Re-probes the daemon until it answers or the grace window elapses.
    /// Returns true as soon as the socket answers; false if it never comes up
    /// in time.
    ///
    /// The window is deliberately generous. Around login launchd starts the
    /// daemon at roughly the same time as the app, and the daemon's cold
    /// process start plus its (blocking) IOKit power registration can take
    /// 15–25 s before the socket is listening. A spurious "not running" verdict
    /// here is expensive: it fires a real admin prompt and a full privileged
    /// reinstall, which is exactly the bug this guards against.
    private static let daemonStartGrace: TimeInterval = 45
    private func confirmDaemonReachable(
        deadline: Date = Date().addingTimeInterval(StatusItemController.daemonStartGrace),
        completion: @escaping (Bool) -> Void
    ) {
        helper.refreshAsync { [weak self] in
            guard let self else { return }
            if self.helper.isLoaded {
                completion(true)
            } else if Date() < deadline {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    self?.confirmDaemonReachable(deadline: deadline, completion: completion)
                }
            } else {
                completion(false)
            }
        }
        menu = nil
        item.menu = menu
            button.image = statusImage()
    private func statusImage() -> NSImage? {
        } else if helper.needsUpgrade {
    private func createMenu() {
        let menu = NSMenu()
        // Version header (static). Bold, greyed — the same dimmed header other
        // menu-bar apps use. AppKit greys disabled items; clicking does
        // nothing. No icon: any SF Symbol here would collide with a mode icon.
        let versionItem = NSMenuItem()
        versionItem.attributedTitle = NSAttributedString(
            string: "MagSleep v\(helper.appVersion)",
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        )
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(NSMenuItem.separator())

        // Mode items (checkmark shows the current mode)
        modeSleepItem.title = "Sleep Mode"
        modeSleepItem.toolTip = "Turn LED off on sleep, restore on wake"
        modeSleepItem.image = NSImage(systemSymbolName: "moon.zzz", accessibilityDescription: nil)
        modeSleepItem.target = self
        modeSleepItem.action = #selector(setSleepMode)
        menu.addItem(modeSleepItem)

        modeAlwaysOffItem.title = "Always Off"
        modeAlwaysOffItem.toolTip = "Keep LED off at all times"
        modeAlwaysOffItem.image = NSImage(systemSymbolName: "bolt.slash", accessibilityDescription: nil)
        modeAlwaysOffItem.target = self
        modeAlwaysOffItem.action = #selector(setAlwaysOffMode)
        menu.addItem(modeAlwaysOffItem)

        modeDisabledItem.title = "Disabled"
        modeDisabledItem.toolTip = "Let macOS control the LED"
        modeDisabledItem.image = NSImage(systemSymbolName: "circle.slash", accessibilityDescription: nil)
        modeDisabledItem.target = self
        modeDisabledItem.action = #selector(setDisabledMode)
        menu.addItem(modeDisabledItem)

        menu.addItem(NSMenuItem.separator())

        // Launch at Login (only meaningful when the app runs from /Applications)
        launchAtLoginItem.title = "Launch at Login"
        launchAtLoginItem.toolTip = helper.canManageLaunchAtLogin
            ? "Start MagSleep automatically at login"
            : "Move MagSleep.app to /Applications to use this"
        launchAtLoginItem.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        launchAtLoginItem.isEnabled = helper.canManageLaunchAtLogin
        launchAtLoginItem.target = self
        launchAtLoginItem.action = #selector(toggleLaunchAtLogin)
        launchAtLoginItem.state = helper.launchesAtLogin ? .on : .off
        menu.addItem(launchAtLoginItem)

        addSettingsToggles(to: menu)

        menu.addItem(NSMenuItem.separator())

        // Check for Updates
        let updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)
        updateItem.toolTip = "Check for a newer version now"
        updateItem.target = self
        menu.addItem(updateItem)

        // Report a Problem (opens a URL — no ellipsis: it takes no further input)
        let reportItem = NSMenuItem(title: "Report a Problem", action: #selector(reportProblem), keyEquivalent: "")
        reportItem.image = NSImage(systemSymbolName: "ant", accessibilityDescription: nil)
        reportItem.toolTip = "Open the GitHub issue tracker"
        reportItem.target = self
        menu.addItem(reportItem)

        menu.addItem(NSMenuItem.separator())

        // Uninstall (confirmation dialog — ellipsis per HIG)
        let uninstallItem = NSMenuItem(title: "Uninstall MagSleep…", action: #selector(uninstall), keyEquivalent: "")
        uninstallItem.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        uninstallItem.toolTip = "Remove the helper and restore the LED to macOS"
        uninstallItem.target = self
        menu.addItem(uninstallItem)

        // About
        let aboutItem = NSMenuItem(title: "About MagSleep…", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        aboutItem.toolTip = "Version and helper status"
        aboutItem.target = self
        menu.addItem(aboutItem)

        // Buy me a coffee — grouped with About, away from the destructive action
        let coffeeItem = NSMenuItem(title: "Buy me a coffee", action: #selector(openCoffee), keyEquivalent: "")
        coffeeItem.image = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)
        coffeeItem.toolTip = "Support the developer"
        coffeeItem.target = self
        menu.addItem(coffeeItem)

        menu.addItem(NSMenuItem.separator())

        // Quit
        let quitItem = NSMenuItem(title: "Quit MagSleep", action: #selector(quit), keyEquivalent: "q")
        quitItem.image = NSImage(systemSymbolName: "xmark.circle", accessibilityDescription: nil)
        quitItem.target = self
        menu.addItem(quitItem)

        self.menu = menu
    }

    /// The settings toggles (night schedule), kept in
    /// their own builder so `createMenu` stays compact.
    private func addSettingsToggles(to menu: NSMenu) {
        nightScheduleItem.title = "Night Schedule"
        nightScheduleItem.toolTip = "Keep the LED off from sunset to sunrise"
        nightScheduleItem.image = NSImage(systemSymbolName: "moon.stars", accessibilityDescription: nil)
        nightScheduleItem.target = self
        nightScheduleItem.action = #selector(toggleNightSchedule)
        // Only meaningful while the daemon is running and enabled: the schedule
        // is enforced by the daemon, so the toggle cannot work without it.
        nightScheduleItem.isEnabled = helper.isLoaded && helper.isEnabled
        nightScheduleItem.state = helper.nightScheduleEnabled ? .on : .off
        menu.addItem(nightScheduleItem)
    }

    @objc private func setSleepMode() {
    @objc private func setAlwaysOffMode() {
    @objc private func setDisabledMode() {
        let alert = NSAlert()
        alert.messageText = "Helper not running"
        alert.informativeText = "MagSleep can't reach the helper. Reconnect it to keep controlling the LED?"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reconnect")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            helper.enable { [weak self] _ in
                self?.updateMenuStates()
    @objc private func toggleLaunchAtLogin() {
            launchAtLoginItem.state = newState ? .on : .off
    @objc private func toggleNightSchedule() {
    @objc private func openCoffee() {
    @objc private func checkForUpdates() {
    @objc private func reportProblem() {
    @objc private func uninstall() {
        let alert = NSAlert()
        alert.messageText = "Uninstall MagSleep"
        alert.informativeText = "This will remove the helper and restore the MagSafe LED to macOS control. This action cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }
            } else {
                self?.showError(self?.failureMessage("Failed to uninstall MagSleep") ?? "Failed to uninstall MagSleep")
    @objc private func quit() {
    @objc private func showAbout() {
        switch helper.helperIsCurrent {
        case .some(true): helperStatus = "Yes"
        case .some(false): helperStatus = "No"
        case .none: helperStatus = "not installed"
        let alert = NSAlert()
        alert.messageText = "MagSleep \(appVersion)"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.accessoryView = makeAboutAccessoryView(appVersion: appVersion, helperStatus: helperStatus)
        alert.runModal()
    /// Builds the About dialog's body + clickable Ko-fi link as a non-editable
    /// text view sized to its laid-out content.
    private func makeAboutAccessoryView(appVersion: String, helperStatus: String) -> NSTextView {
        // NSTextView renders the link underline below the descenders (a
        // link-styled NSButton draws it at the baseline, where the "p" legs cut
        // through it) and handles link clicks without the NSTextField
        // field-editor bug that re-centered the text and dropped the link.
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center

        let body = NSMutableAttributedString()
        body.append(NSAttributedString(
            string: "A tiny menu bar app that turns off the MagSafe LED on sleep and restores it on wake — "
                + "or keeps it off completely in Always Off mode.\n\n"
                + "Application version: \(appVersion)\nHelper up to date: \(helperStatus)\n\n"
                + "Made with ♥️ by Abitbol\n\n",
            attributes: [
                // Explicit dynamic color: without it the text view falls back to
                // black, which is unreadable on the alert's dark background in
                // Dark Mode. `textColor` is white in Dark Mode, near-black in
                // Light Mode, so it stays legible either way.
                .foregroundColor: NSColor.textColor,
                .paragraphStyle: centered,
            ]
        ))
        body.append(NSAttributedString(
            string: "Support me on Kofi ☕",
            attributes: [.link: MagSleep.coffeeURL, .paragraphStyle: centered]
        ))

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true // required for link activation
        textView.drawsBackground = false
        textView.isRichText = true
        textView.textContainerInset = .zero
        textView.autoresizingMask = []
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: 420, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 420, height: CGFloat.greatestFiniteMagnitude)
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        textView.delegate = self
        textView.textStorage?.setAttributedString(body)

        // Size the text view to its laid-out content so the alert matches.
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        let height = ceil(textView.layoutManager?.usedRect(for: textView.textContainer!).height ?? 0)
        textView.frame = NSRect(x: 0, y: 0, width: 420, height: max(height, 1))
        return textView
    }

    // MARK: - NSTextViewDelegate

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        if let url = link as? URL {
            NSWorkspace.shared.open(url)
            return true
        }
        return false
    }

        statusItem?.button?.image = statusImage()
        // Update mode selection
        if !helper.isEnabled {
            modeSleepItem.state = .off
            modeAlwaysOffItem.state = .off
            modeDisabledItem.state = .on
        } else {
            modeDisabledItem.state = .off
            switch helper.mode {
            case .sleep:
                modeSleepItem.state = .on
                modeAlwaysOffItem.state = .off
            case .alwaysOff:
                modeSleepItem.state = .off
                modeAlwaysOffItem.state = .on
            }
        }

        // Update launch at login
        launchAtLoginItem.state = helper.launchesAtLogin ? .on : .off

        // Night schedule toggle.
        nightScheduleItem.state = helper.nightScheduleEnabled ? .on : .off
        nightScheduleItem.isEnabled = helper.isLoaded && helper.isEnabled
        let alert = NSAlert()
        alert.messageText = "Launch at Login?"
        alert.informativeText = "Launch MagSleep at login so it can manage your MagSafe LED automatically?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Yes")
        alert.addButton(withTitle: "No")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
                launchAtLoginItem.state = .on
        let alert = NSAlert()
        alert.messageText = "Outdated Helper Detected"
        alert.informativeText = "The installed helper is outdated. MagSleep requires the helper to be updated to function properly."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Update Helper")
        alert.addButton(withTitle: "Later")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
                if !success {
                    self.handleHelperFailure("Failed to update helper")
    /// offer a full reinstall instead of a dead-end error.
        let alert = NSAlert()
        alert.messageText = "Can't connect to helper"
        alert.informativeText = "MagSleep installed the helper but can't reach it. "
            + "Reinstalling usually fixes this — you will be asked for your admin password."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reinstall Helper")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
                } else {
        let alert = NSAlert()
        alert.messageText = "MagSleep"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()