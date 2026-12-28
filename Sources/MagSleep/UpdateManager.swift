    /// silently when nil, so expose the failure for the menu to react to.
            log.error("Sparkle failed to start: \(String(describing: error), privacy: .public)")
    /// "Check for Updates…" menu action (shows Sparkle's update UI).
        updater?.checkForUpdates()