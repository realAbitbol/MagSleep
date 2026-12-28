    private let clientIdleTimeout: TimeInterval = 10
    private var idleSweepTimer: Timer?
    /// - Parameter queue: the serial queue the server runs on. Defaults to the
    ///   main queue (what the daemon uses); tests pass their own queue so they
    ///   can drive the server without pumping the main run loop.
            if self?.listenFD == fd {
                self?.listenFD = -1
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
        RunLoop.main.add(timer, forMode: .default)
        idleSweepTimer?.invalidate()