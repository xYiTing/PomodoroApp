import Cocoa
import UserNotifications

class AppDelegate: NSObject, NSApplicationDelegate, TimerControllerDelegate {

    private var statusItem: NSStatusItem!
    private var timerController: TimerController!
    private var musicController: MusicController!
    private var menu: NSMenu!
    private var panelView: PanelView!
    private var panelItem: NSMenuItem!
    private var settingsWindowController: SettingsWindowController?

    // MARK: - App Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        timerController = TimerController()
        timerController.delegate = self
        musicController = MusicController()

        setupStatusBar()
        setupMenu()
        requestNotificationPermission()

        // Start NetEase API
        NeteaseAPIManager.shared.start { success in
            if success {
                NeteaseAPIClient.shared.loadCookies()
            }
        }

        // Listen for NetEase playlist selection
        NotificationCenter.default.addObserver(
            forName: .neteasePlaylistSelected, object: nil, queue: .main
        ) { [weak self] notification in
            guard let tracks = notification.userInfo?["tracks"]
                as? [NeteaseTrack]
            else { return }
            self?.musicController.setNeteasePlaylist(tracks: tracks)
            self?.panelView.refresh()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        musicController.pause()
        NeteaseAPIManager.shared.stop()
    }

    // MARK: - Status Bar

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = timerController.statusText
            button.font = NSFont.monospacedDigitSystemFont(
                ofSize: NSFont.smallSystemFontSize, weight: .regular)
        }
    }

    // MARK: - Menu

    private func setupMenu() {
        menu = NSMenu()

        // Custom view panel — the main control panel
        panelView = PanelView(frame: NSRect(x: 0, y: 0, width: 220, height: 210))
        panelView.timerController = timerController
        panelView.musicController = musicController
        panelView.onSettings = { [weak self] in
            self?.menu.cancelTracking()
            self?.openSettings()
        }

        panelItem = NSMenuItem()
        panelItem.view = panelView
        menu.addItem(panelItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(
            title: "Quit Pomodoro", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = .command
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func quitApp() {
        timerController.pause()
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Settings

    @objc private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                timerController: timerController, musicController: musicController)
        }
        settingsWindowController?.showWindow()
    }

    // MARK: - TimerControllerDelegate

    func timerDidTick(controller: TimerController) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let button = self.statusItem.button {
                button.title = controller.statusText
            }
            self.panelView.refreshTimerDisplay()
        }
    }

    func timerDidFinish(controller: TimerController) {
        DispatchQueue.main.async { [weak self] in
            self?.sendNotification(phase: controller.phase)
            NSSound.beep()
        }
    }

    func timerDidChangeState(controller: TimerController) {
        DispatchQueue.main.async { [weak self] in
            self?.panelView.refresh()
        }
    }


    // MARK: - Notifications

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) {
            _, _ in
        }
    }

    private func sendNotification(phase: PomodoroPhase) {
        let content = UNMutableNotificationContent()
        content.sound = .default

        switch phase {
        case .work:
            content.title = "Work Complete!"
            content.body = "Time for a break."
        case .shortBreak:
            content.title = "Break Over!"
            content.body = "Time to get back to work."
        case .longBreak:
            content.title = "Long Break Over!"
            content.body = "Ready for the next round."
        }

        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
