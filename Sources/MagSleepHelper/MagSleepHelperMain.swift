    private var isSleeping = false
    /// Display (not full-system) sleep: LED off in Sleep Mode while the screen
    /// is asleep. Fed by IODisplayWrangler interest notifications.
    private var isDisplayAsleep = false
    // periphery:ignore - retained for lifetime (the IONotificationPort must
    // stay alive for the display-sleep callbacks); never read.
    /// Last color successfully written to the SMC. Drives the dedup in
    /// `applyMode` (see below). Updated only on success, so a failed write is
    /// retried on the next tick.
    private var lastWrittenColor: MagSafeLED.Color?
        isSleeping = isSystemSleeping()
        registerForDisplaySleepNotifications()
        let target = LEDTarget.color(
            for: config,
            isSystemSleeping: isSleeping,
            isDisplayAsleep: isDisplayAsleep,
            isNight: isNight()
        )
        // Skip the write only when the LED is already under macOS control
        // (target == .system) AND we already wrote that — re-writing `.system`
        // every 3s is pure SMC churn (~28,800 writes/day), and nothing can flip
        // the LED out from under macOS. An explicit `.off` target is ALWAYS
        // re-asserted: macOS flips the wire value on plug/unplug (Always Off
        // must win) and a failed write must be retried. The same rule is what
        // lets the 3s re-assert timer converge the LED back to macOS control at
        // sunrise within seconds instead of waiting up to 30 minutes for the
        // next sun-schedule refresh.
        if target == .system && lastWrittenColor == .system {
            lastWrittenColor = color
            isSleeping = true
            isDisplayAsleep = true
            isSleeping = false
            isDisplayAsleep = false
    // MARK: - Display Sleep (IODisplayWrangler interest notifications)
    /// Registers for display power events on the IODisplayWrangler service.
    /// This is the mechanism that works from a system daemon with no GUI
    /// session: NSWorkspace screen notifications and CGDisplay callbacks both
    /// require an NSApplication/WindowServer connection and silently drop
    /// events in a bare CLI daemon, whereas IOKit interest notifications do
    /// not. The daemon already runs a CFRunLoop, so the notification port's
    /// run-loop source slots straight in.
    private func registerForDisplaySleepNotifications() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("IODisplayWrangler"))
            // IONotificationPortGetRunLoopSource returns a borrowed (+0)
            // reference; the port (displayNotificationPort) retains the source
            // for the daemon's lifetime, so no extra retain is needed.
            isDisplayAsleep = true
            applyMode()
            isDisplayAsleep = false
            applyMode()
        guard config.enabled else { return }
        // Heal a dropped systemHasPoweredOn: the dynamic store is authoritative,
        // so a missed wake message cannot pin the LED off forever (the watchdog
        // would otherwise faithfully re-assert the stale asleep state).
        if isSleeping, currentSystemPowerState() == false {
            isSleeping = false
            isDisplayAsleep = false
        applyMode()
    /// Heuristic used once at startup to seed `isSleeping` (covers the case
    /// where launchd revives us while the Mac is still asleep). Not used for
    /// ongoing detection — that comes from IORegisterForSystemPower events.
    /// Cross-checked against the live power state to avoid the false positive
    /// of a revive shortly after wake (LED forced off while the Mac is awake).
    private func isSystemSleeping() -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: sleepFile),
              let mtime = attributes[.modificationDate] as? Date else {
            return false
        // If sleepimage was modified recently (within last 30 seconds), consider system sleeping
        let heuristic = Date().timeIntervalSince(mtime) < 30
        return currentSystemPowerState() ?? heuristic
    /// Reads the current system power state from the dynamic store. Returns
    /// `true` when the system is asleep, `false` when awake, and `nil` when
    /// the state cannot be determined (so callers fall back to their own
    /// heuristic).
    private func currentSystemPowerState() -> Bool? {
        let key = "State:/IOKit/PowerManagement/CurrentSystemPower" as CFString
        guard let store = SCDynamicStoreCreate(nil, "com.magsleep.helper.power" as CFString, nil, nil),
              let value = SCDynamicStoreCopyValue(store, key),
              let dict = value as? [String: Any],
              let asleep = dict["System Sleep"] as? Bool else {
        return asleep