                    try? self.helper.setLaunchesAtLogin(true)
                self.helper.setMode(mode) { [weak self] _ in
                    self?.finish()
                self.installButton.isEnabled = true
                self.cancelAndQuitButton.isEnabled = true
                self.statusLabel.isHidden = false
                self.statusLabel.textColor = .systemRed
                self.statusLabel.stringValue = message
        // focus border on a card.
        NotificationCenter.default.addObserver(
        didSet { updateAppearance() }
        isSelected ? "1" : "0"