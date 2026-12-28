    init() {
        // Load the cheap local state synchronously so the first menu draw is
        // populated, then probe liveness off-main: this is constructed on the
        // main thread at launch, and a stalled daemon must never freeze the UI.
        refreshAsync()
        let fm = FileManager.default
        isInstalled = fm.fileExists(atPath: MagSleep.helperPlistPath)
            && fm.fileExists(atPath: MagSleep.helperBinaryPath)
    /// Re-reads install presence + config, and performs the (potentially
    /// blocking) socket probe off the main thread, delivering the updated state
    /// on the main queue. The way to refresh: a slow or unresponsive daemon can
    /// never stall the UI.
        let fm = FileManager.default
        isInstalled = fm.fileExists(atPath: MagSleep.helperPlistPath)
            && fm.fileExists(atPath: MagSleep.helperBinaryPath)
            completion?()
            guard let self else { return }
            let loaded = HelperConnection.probe()
            DispatchQueue.main.async {
                self.isLoaded = loaded
                if loaded {
                    self.connectionFailed = false
                self.loadConfig()
                completion?()

        // The daemon writes the config world-readable (0644) so the app can
        // reflect the real mode/enabled state. If it can't be read yet (e.g.
        // first launch right after install), keep the last known state.
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: MagSleep.configFilePath)),
              let config = try? PropertyListDecoder().decode(DaemonConfig.self, from: data) else {
            return
        }
    /// Reloads the mode/enabled/night state from the daemon's config file
    /// WITHOUT the blocking socket probe — for contexts (e.g. the AppleScript
    /// bridge on the main thread) where a probe would stall the UI. `isLoaded`
    /// keeps its last probed value.
    func refreshFromDisk() {
        isInstalled = FileManager.default.fileExists(atPath: MagSleep.helperPlistPath)
            && FileManager.default.fileExists(atPath: MagSleep.helperBinaryPath)
        guard isInstalled else {
            mode = .sleep
            isEnabled = false
            nightScheduleEnabled = false
            return
        }
        loadConfig()
    }

        return try? String(contentsOfFile: MagSleep.helperVersionFilePath, encoding: .utf8)
    private var helperRevision: String {
    /// Content hash of the helper binary bundled with this app. Signing-
    /// independent, so it can be compared against the installed binary even
    /// though the two were signed by different codesign versions.
    private var bundledHelperContentHash: String? {
        guard let path = Bundle.main.path(forResource: "magsleep-helper", ofType: nil) else { return nil }
        return MachOContentHash.hexSHA256(of: URL(fileURLWithPath: path))
    /// Content hash of the currently installed helper binary.
    private var installedHelperContentHash: String? {
        MachOContentHash.hexSHA256(of: URL(fileURLWithPath: MagSleep.helperBinaryPath))
    /// (nil when the helper is not installed). Decided by comparing the actual
    /// binaries: the recorded revision can drift from the installed binary (a
    /// failed install leaves the new binary in place with the old version
    /// file), and a cdhash comparison would false-positive across machines
    /// with different codesign versions. Falls back to the revision when the
    /// binaries can't be read.
        if let installed = installedHelperContentHash, let bundled = bundledHelperContentHash {
            return !HelperVersioning.shouldReinstall(
                installedContentHash: installed,
                bundledContentHash: bundled
            )
        }
        return !HelperVersioning.shouldReinstall(
            installedRevision: helperVersion,
            bundledRevision: helperRevision
        )
        if let installed = installedHelperContentHash, let bundled = bundledHelperContentHash {
            return HelperVersioning.shouldReinstall(
                installedContentHash: installed,
                bundledContentHash: bundled
            )
        }
        return HelperVersioning.shouldReinstall(
            installedRevision: helperVersion,
            bundledRevision: helperRevision
        )
        runPrivilegedScript(named: "install-helper.sh", args: [helperRevision]) { [weak self] success in
                        self.refreshAsync()
                        self.refreshAsync()
            self.isEnabled = false
            if !success {
                self.refreshAsync()