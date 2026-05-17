import Cocoa

class NeteaseAuthController: NSWindowController {

    private let imageView = NSImageView(frame: NSRect(x: 25, y: 75, width: 250, height: 250))
    private let statusLabel = NSTextField(
        frame: NSRect(x: 25, y: 40, width: 250, height: 24))
    private let cancelButton = NSButton(
        frame: NSRect(x: 115, y: 10, width: 70, height: 24))

    private var pollTimer: Timer?
    private var qrKey: String = ""
    private var pollCount = 0

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "NetEase Login"
        window.center()
        super.init(window: window)
        buildUI(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    func beginLogin() {
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        statusLabel.stringValue = "Generating QR code..."
        fetchQR()
    }

    // MARK: - UI

    private func buildUI(window: NSWindow) {
        guard let contentView = window.contentView else { return }

        imageView.imageScaling = .scaleProportionallyUpOrDown
        contentView.addSubview(imageView)

        statusLabel.isEditable = false
        statusLabel.isBordered = false
        statusLabel.backgroundColor = nil
        statusLabel.alignment = .center
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        contentView.addSubview(statusLabel)

        cancelButton.title = "Cancel"
        cancelButton.bezelStyle = .rounded
        cancelButton.target = self
        cancelButton.action = #selector(cancelLogin)
        contentView.addSubview(cancelButton)
    }

    // MARK: - QR Flow

    private func fetchQR() {
        NeteaseAPIClient.shared.getQRKey { [weak self] result in
            switch result {
            case .success(let key):
                self?.qrKey = key
                self?.loadQRImage(key: key)
            case .failure(let err):
                self?.statusLabel.stringValue = "API error: \(err)"
            }
        }
    }

    private func loadQRImage(key: String) {
        NeteaseAPIClient.shared.getQRImage(key: key) { [weak self] result in
            switch result {
            case .success(let data):
                self?.imageView.image = NSImage(data: data)
                self?.statusLabel.stringValue = "Scan with NetEase Cloud Music app"
                self?.startPolling()
            case .failure(let err):
                self?.statusLabel.stringValue = "Failed to load QR: \(err)"
            }
        }
    }

    private func startPolling() {
        pollCount = 0
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(
            withTimeInterval: 2.0, repeats: true
        ) { [weak self] _ in
            self?.pollStatus()
        }
    }

    private func pollStatus() {
        pollCount += 1
        if pollCount > 150 {
            cancelLogin()
            return
        }

        NeteaseAPIClient.shared.checkQRStatus(key: qrKey) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let status):
                switch status {
                case .waiting:
                    self.statusLabel.stringValue =
                        "Waiting for scan... (\(self.pollCount))"
                case .scanned:
                    self.statusLabel.stringValue =
                        "Scanned! Confirm in the app..."
                case .succeeded:
                    self.pollTimer?.invalidate()
                    self.pollTimer = nil
                    self.statusLabel.stringValue = "Login successful!"
                    NeteaseAPIClient.shared.saveCookies()
                    NotificationCenter.default.post(
                        name: .neteaseLoginSucceeded, object: nil)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        self.window?.close()
                    }
                case .expired:
                    self.pollTimer?.invalidate()
                    self.statusLabel.stringValue =
                        "QR expired. Refreshing..."
                    DispatchQueue.main.asyncAfter(
                        deadline: .now() + 1.0
                    ) {
                        self.fetchQR()
                    }
                }
            case .failure:
                // Silently retry on transient errors
                break
            }
        }
    }

    @objc private func cancelLogin() {
        pollTimer?.invalidate()
        pollTimer = nil
        window?.close()
    }
}

extension Notification.Name {
    static let neteaseLoginSucceeded = Notification.Name(
        "neteaseLoginSucceeded")
    static let neteasePlaylistSelected = Notification.Name(
        "neteasePlaylistSelected")
    static let musicStateChanged = Notification.Name(
        "musicStateChanged")
}
