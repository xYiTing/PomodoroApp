import Cocoa

class PanelView: NSView {

    weak var timerController: TimerController? {
        didSet { refresh() }
    }
    weak var musicController: MusicController?

    var onSettings: (() -> Void)?

    private var phaseLabel: NSTextField!
    private var timeLabel: NSTextField!
    private var sessionLabel: NSTextField!
    private var toggleButton: NSButton!
    private var resetButton: NSButton!
    private var skipButton: NSButton!
    private var musicButton: NSButton!
    private var volumeSlider: NSSlider!
    private var trackLabel: NSTextField!
    private var nextButton: NSButton!

    override init(frame: NSRect) {
        super.init(frame: frame)
        buildUI()
        NotificationCenter.default.addObserver(
            forName: .musicStateChanged, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshMusicDisplay()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private func buildUI() {
        // Phase label
        phaseLabel = makeLabel(
            frame: NSRect(x: 0, y: 170, width: 220, height: 20),
            fontSize: 13, alignment: .center, color: .secondaryLabelColor)
        phaseLabel.stringValue = "Ready"
        addSubview(phaseLabel)

        // Time
        timeLabel = makeLabel(
            frame: NSRect(x: 0, y: 124, width: 220, height: 46),
            fontSize: 38, alignment: .center, color: .controlTextColor)
        timeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 38, weight: .medium)
        timeLabel.stringValue = "40:00"
        addSubview(timeLabel)

        // Session
        sessionLabel = makeLabel(
            frame: NSRect(x: 0, y: 110, width: 220, height: 16),
            fontSize: 10, alignment: .center, color: .tertiaryLabelColor)
        sessionLabel.stringValue = "Session 0"
        addSubview(sessionLabel)

        // Divider line
        let divider = NSBox(frame: NSRect(x: 12, y: 98, width: 196, height: 1))
        divider.boxType = .separator
        addSubview(divider)

        // Volume slider
        volumeSlider = NSSlider(frame: NSRect(x: 12, y: 70, width: 196, height: 20))
        volumeSlider.minValue = 0.0
        volumeSlider.maxValue = 1.0
        volumeSlider.doubleValue = 0.40
        volumeSlider.isContinuous = true
        volumeSlider.target = self
        volumeSlider.action = #selector(volumeChanged)
        addSubview(volumeSlider)

        // Buttons
        toggleButton = makeButton(
            frame: NSRect(x: 16, y: 36, width: 80, height: 26),
            title: "Start", action: #selector(toggleTapped))
        addSubview(toggleButton)

        resetButton = makeButton(
            frame: NSRect(x: 100, y: 36, width: 54, height: 26),
            title: "Reset", action: #selector(resetTapped))
        addSubview(resetButton)

        skipButton = makeButton(
            frame: NSRect(x: 158, y: 36, width: 46, height: 26),
            title: "Skip", action: #selector(skipTapped))
        addSubview(skipButton)

        // Track info + next (bottom row — only visible for NetEase mode)
        trackLabel = NSTextField(frame: NSRect(x: 12, y: 4, width: 170, height: 24))
        trackLabel.isEditable = false
        trackLabel.isBordered = false
        trackLabel.backgroundColor = nil
        trackLabel.font = NSFont.systemFont(ofSize: 10)
        trackLabel.textColor = .secondaryLabelColor
        trackLabel.lineBreakMode = .byTruncatingTail
        trackLabel.isHidden = true
        addSubview(trackLabel)

        nextButton = NSButton(frame: NSRect(x: 184, y: 2, width: 24, height: 24))
        nextButton.title = "\u{23ED}"
        nextButton.bezelStyle = .inline
        nextButton.isBordered = false
        nextButton.font = NSFont.systemFont(ofSize: 12)
        nextButton.target = self
        nextButton.action = #selector(nextTrackTapped)
        nextButton.isHidden = true
        addSubview(nextButton)

        // Music toggle
        musicButton = NSButton(frame: NSRect(x: 150, y: 172, width: 26, height: 18))
        musicButton.title = "\u{266A}"
        musicButton.bezelStyle = .inline
        musicButton.isBordered = false
        musicButton.font = NSFont.systemFont(ofSize: 13)
        musicButton.target = self
        musicButton.action = #selector(musicTapped)
        addSubview(musicButton)

        // Settings gear
        let gearButton = NSButton(frame: NSRect(x: 180, y: 172, width: 28, height: 18))
        gearButton.title = "\u{2699}"
        gearButton.bezelStyle = .inline
        gearButton.isBordered = false
        gearButton.font = NSFont.systemFont(ofSize: 13)
        gearButton.target = self
        gearButton.action = #selector(settingsTapped)
        addSubview(gearButton)
    }

    func refresh() {
        guard let tc = timerController else { return }
        phaseLabel.stringValue = tc.phase.rawValue
        sessionLabel.stringValue = "Session \(tc.sessionCount)"

        switch tc.state {
        case .idle: toggleButton.title = "Start"
        case .running: toggleButton.title = "Pause"
        case .paused: toggleButton.title = "Resume"
        }

        let active = tc.state != .idle || tc.sessionCount > 0
        resetButton.isEnabled = active
        skipButton.isEnabled = tc.state != .idle

        refreshTimerDisplay()
        refreshMusicDisplay()
    }

    func refreshTimerDisplay() {
        guard let tc = timerController else { return }
        timeLabel.stringValue = tc.timeString
    }

    func refreshMusicDisplay() {
        guard let mc = musicController else { return }
        volumeSlider.doubleValue = Double(mc.volume)
        musicButton.contentTintColor = mc.isPlaying ? .systemBlue : .secondaryLabelColor

        let isNetease = mc.currentPreset == .neteaseCloud
        trackLabel.isHidden = !isNetease
        nextButton.isHidden = !isNetease

        if isNetease {
            if let track = mc.currentTrack {
                trackLabel.stringValue = "\u{266B} \(track.name) — \(track.artists)"
            } else {
                trackLabel.stringValue = "No playlist selected"
            }
            nextButton.isEnabled = mc.isPlaying
        }
    }

    // MARK: - Actions

    @objc private func toggleTapped() {
        guard let tc = timerController else { return }
        switch tc.state {
        case .idle, .paused: tc.start()
        case .running: tc.pause()
        }
    }

    @objc private func resetTapped() {
        timerController?.reset()
    }

    @objc private func skipTapped() {
        timerController?.skip()
    }

    @objc private func musicTapped() {
        musicController?.toggle()
        refreshMusicDisplay()
    }

    @objc private func volumeChanged() {
        musicController?.volume = Float(volumeSlider.doubleValue)
    }

    @objc private func nextTrackTapped() {
        musicController?.nextTrack()
        refreshMusicDisplay()
    }

    @objc private func settingsTapped() {
        onSettings?()
    }

    // MARK: - Helpers

    private func makeLabel(
        frame: NSRect, fontSize: CGFloat, alignment: NSTextAlignment, color: NSColor
    ) -> NSTextField {
        let label = NSTextField(frame: frame)
        label.isEditable = false
        label.isBordered = false
        label.backgroundColor = nil
        label.font = NSFont.systemFont(ofSize: fontSize)
        label.alignment = alignment
        label.textColor = color
        return label
    }

    private func makeButton(
        frame: NSRect, title: String, action: Selector
    ) -> NSButton {
        let button = NSButton(frame: frame)
        button.title = title
        button.bezelStyle = .rounded
        button.font = NSFont.systemFont(ofSize: 11)
        button.target = self
        button.action = action
        return button
    }
}
