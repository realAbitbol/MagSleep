        // Reuse one HelperManager instead of creating a fresh one per query
        // (its init performs a blocking socket probe on the main thread).
        // Refresh from the config file only — no probe — so the status is
        // current without stalling the UI.
        helper.refreshFromDisk()
    static let shared = HelperManager()