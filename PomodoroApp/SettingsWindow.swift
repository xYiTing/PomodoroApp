import Cocoa

class SettingsWindowController: NSWindowController {

    private weak var timerController: TimerController?
    private weak var musicController: MusicController?

    private let workField: NSTextField
    private let shortBreakField: NSTextField
    private let longBreakField: NSTextField
    private let presetPopup: NSPopUpButton

    // NetEase controls
    private let neteaseDivider: NSBox
    private let neteaseTitle: NSTextField
    private let neteaseStatusLabel: NSTextField
    private let neteaseLoginButton: NSButton
    private let neteaseBrowseButton: NSButton
    private let neteaseLogoutButton: NSButton

    private var authController: NeteaseAuthController?
    private var playlistController: NeteasePlaylistController?
    private var notificationTokens: [NSObjectProtocol] = []

    init(timerController: TimerController, musicController: MusicController) {
        self.timerController = timerController
        self.musicController = musicController

        workField = NSTextField(frame: NSRect(x: 140, y: 128, width: 60, height: 22))
        shortBreakField = NSTextField(frame: NSRect(x: 140, y: 96, width: 60, height: 22))
        longBreakField = NSTextField(frame: NSRect(x: 140, y: 64, width: 60, height: 22))
        presetPopup = NSPopUpButton(frame: NSRect(x: 100, y: 148, width: 150, height: 22))

        neteaseStatusLabel = NSTextField(frame: NSRect(x: 16, y: 32, width: 200, height: 16))
        neteaseLoginButton = NSButton(frame: NSRect(x: 16, y: 6, width: 110, height: 22))
        neteaseBrowseButton = NSButton(frame: NSRect(x: 134, y: 6, width: 110, height: 22))
        neteaseLogoutButton = NSButton(frame: NSRect(x: 16, y: 6, width: 110, height: 22))
        neteaseDivider = NSBox(frame: NSRect(x: 12, y: 50, width: 256, height: 1))
        neteaseTitle = NSTextField(frame: NSRect(x: 16, y: 48, width: 100, height: 14))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Settings"
        window.center()

        super.init(window: window)

        buildContent(window: window)
        loadCurrentValues()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    deinit {
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    func showWindow() {
        loadCurrentValues()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func loadCurrentValues() {
        guard let tc = timerController else { return }
        workField.integerValue = Int(tc.workDuration) / 60
        shortBreakField.integerValue = Int(tc.shortBreakDuration) / 60
        longBreakField.integerValue = Int(tc.longBreakDuration) / 60

        if let mc = musicController {
            presetPopup.selectItem(withTitle: mc.currentPreset.rawValue)
        }
        presetChanged()
        refreshLoginState()
    }

    private func buildContent(window: NSWindow) {
        guard let contentView = window.contentView else { return }

        let font = NSFont.systemFont(ofSize: 11)

        func makeLabel(_ text: String, y: CGFloat) {
            let label = NSTextField(frame: NSRect(x: 16, y: y + 2, width: 120, height: 18))
            label.stringValue = text
            label.isEditable = false
            label.isBordered = false
            label.backgroundColor = nil
            label.font = font
            contentView.addSubview(label)
        }

        func makeMinLabel(y: CGFloat) {
            let label = NSTextField(frame: NSRect(x: 204, y: y + 2, width: 40, height: 18))
            label.stringValue = "min"
            label.isEditable = false
            label.isBordered = false
            label.backgroundColor = nil
            label.font = font
            contentView.addSubview(label)
        }

        // NetEase section (bottom)
        neteaseDivider.boxType = .separator
        contentView.addSubview(neteaseDivider)

        neteaseTitle.stringValue = "NetEase Cloud"
        neteaseTitle.isEditable = false
        neteaseTitle.isBordered = false
        neteaseTitle.backgroundColor = nil
        neteaseTitle.font = NSFont.boldSystemFont(ofSize: 9)
        neteaseTitle.textColor = .secondaryLabelColor
        contentView.addSubview(neteaseTitle)

        neteaseStatusLabel.isEditable = false
        neteaseStatusLabel.isBordered = false
        neteaseStatusLabel.backgroundColor = nil
        neteaseStatusLabel.font = NSFont.systemFont(ofSize: 9)
        neteaseStatusLabel.textColor = .tertiaryLabelColor
        neteaseStatusLabel.stringValue = "Not logged in"
        neteaseStatusLabel.identifier = NSUserInterfaceItemIdentifier("netease_status")
        contentView.addSubview(neteaseStatusLabel)

        neteaseLoginButton.title = "Login with QR"
        neteaseLoginButton.bezelStyle = .rounded
        neteaseLoginButton.font = NSFont.systemFont(ofSize: 10)
        neteaseLoginButton.target = self
        neteaseLoginButton.action = #selector(loginTapped)
        neteaseLoginButton.identifier = NSUserInterfaceItemIdentifier("netease_login")
        contentView.addSubview(neteaseLoginButton)

        neteaseBrowseButton.title = "Browse Playlists"
        neteaseBrowseButton.bezelStyle = .rounded
        neteaseBrowseButton.font = NSFont.systemFont(ofSize: 10)
        neteaseBrowseButton.target = self
        neteaseBrowseButton.action = #selector(browseTapped)
        neteaseBrowseButton.isEnabled = false
        neteaseBrowseButton.identifier = NSUserInterfaceItemIdentifier("netease_browse")
        contentView.addSubview(neteaseBrowseButton)

        neteaseLogoutButton.title = "Logout"
        neteaseLogoutButton.bezelStyle = .rounded
        neteaseLogoutButton.font = NSFont.systemFont(ofSize: 10)
        neteaseLogoutButton.target = self
        neteaseLogoutButton.action = #selector(logoutTapped)
        neteaseLogoutButton.isHidden = true
        neteaseLogoutButton.identifier = NSUserInterfaceItemIdentifier("netease_logout")
        contentView.addSubview(neteaseLogoutButton)

        // Music preset
        makeLabel("Music", y: 148)
        presetPopup.removeAllItems()
        for preset in MusicPreset.allCases {
            presetPopup.addItem(withTitle: preset.rawValue)
        }
        presetPopup.font = font
        presetPopup.target = self
        presetPopup.action = #selector(presetChanged)
        contentView.addSubview(presetPopup)

        // Timer durations
        makeLabel("Work Duration", y: 128)
        makeMinLabel(y: 128)
        workField.font = font
        contentView.addSubview(workField)

        makeLabel("Short Break", y: 96)
        makeMinLabel(y: 96)
        shortBreakField.font = font
        contentView.addSubview(shortBreakField)

        makeLabel("Long Break", y: 64)
        makeMinLabel(y: 64)
        longBreakField.font = font
        contentView.addSubview(longBreakField)

        // Save button
        let saveButton = NSButton(
            frame: NSRect(x: 90, y: 215, width: 100, height: 24))
        saveButton.title = "Apply"
        saveButton.bezelStyle = .rounded
        saveButton.target = self
        saveButton.action = #selector(saveSettings)
        contentView.addSubview(saveButton)

        // Listen for login success
        let token1 = NotificationCenter.default.addObserver(
            forName: .neteaseLoginSucceeded, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshLoginState()
        }
        let token2 = NotificationCenter.default.addObserver(
            forName: .neteasePlaylistSelected, object: nil, queue: .main
        ) { [weak self] _ in
            self?.presetPopup.selectItem(
                withTitle: MusicPreset.neteaseCloud.rawValue)
            self?.presetChanged()
        }
        notificationTokens = [token1, token2]
    }

    // MARK: - NetEase actions

    private func refreshLoginState() {
        NeteaseAPIClient.shared.checkLoginStatus { [weak self] loggedIn in
            guard let self else { return }
            DispatchQueue.main.async {
                if loggedIn {
                    NeteaseAPIClient.shared.getNickname { result in
                        if case .success(let nick) = result {
                            self.neteaseStatusLabel.stringValue =
                                "Logged in as \(nick)"
                        } else {
                            self.neteaseStatusLabel.stringValue =
                                "Logged in"
                        }
                    }
                    self.neteaseLoginButton.isHidden = true
                    self.neteaseLogoutButton.isHidden = false
                    self.neteaseBrowseButton.isEnabled = true
                } else {
                    self.neteaseStatusLabel.stringValue = "Not logged in"
                    self.neteaseLoginButton.isHidden = false
                    self.neteaseLogoutButton.isHidden = true
                    self.neteaseBrowseButton.isEnabled = false
                }
            }
        }
    }

    @objc private func loginTapped() {
        authController = NeteaseAuthController()
        authController?.beginLogin()
    }

    @objc private func browseTapped() {
        playlistController = NeteasePlaylistController()
        playlistController?.beginBrowsing()
    }

    @objc private func logoutTapped() {
        NeteaseAPIClient.shared.clearCookies()
        refreshLoginState()
    }

    @objc private func presetChanged() {
        let isNetease =
            presetPopup.titleOfSelectedItem == MusicPreset.neteaseCloud.rawValue

        neteaseDivider.isHidden = !isNetease
        neteaseTitle.isHidden = !isNetease
        neteaseStatusLabel.isHidden = !isNetease
        neteaseLoginButton.isHidden = !isNetease
        neteaseBrowseButton.isHidden = !isNetease
        neteaseLogoutButton.isHidden = !isNetease

        if isNetease {
            refreshLoginState()
        }
    }

    // MARK: - Save

    @objc private func saveSettings() {
        guard let tc = timerController else { return }
        tc.workDuration = TimeInterval(max(1, workField.integerValue)) * 60
        tc.shortBreakDuration = TimeInterval(max(1, shortBreakField.integerValue)) * 60
        tc.longBreakDuration = TimeInterval(max(1, longBreakField.integerValue)) * 60

        if tc.state == .idle && tc.sessionCount == 0 {
            tc.remainingSeconds = tc.workDuration
        }
        tc.delegate?.timerDidTick(controller: tc)

        if let mc = musicController {
            let selectedTitle = presetPopup.titleOfSelectedItem ?? ""
            if let preset = MusicPreset.allCases.first(where: { $0.rawValue == selectedTitle }) {
                mc.switchPreset(preset)
            }
        }

        window?.close()
    }
}
