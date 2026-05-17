import Cocoa

class NeteasePlaylistController: NSWindowController, NSTableViewDataSource,
    NSTableViewDelegate
{

    private var playlists: [NeteasePlaylist] = []
    private var likedSongCount = 0
    private var uid: Int = 0
    private let coverCache = NSCache<NSNumber, NSImage>()

    private let tableView = NSTableView(frame: .zero)
    private let scrollView = NSScrollView(frame: NSRect(x: 16, y: 50, width: 368, height: 260))
    private let statusLabel = NSTextField(
        frame: NSRect(x: 16, y: 16, width: 200, height: 24))
    private let selectButton = NSButton(
        frame: NSRect(x: 280, y: 16, width: 80, height: 24))
    private let cancelButton = NSButton(
        frame: NSRect(x: 360, y: 16, width: 24, height: 24))

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 340),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Your Playlists"
        window.center()
        super.init(window: window)
        buildUI(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    func beginBrowsing() {
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        statusLabel.stringValue = "Checking login..."

        NeteaseAPIClient.shared.checkLoginStatus { [weak self] loggedIn in
            guard let self else { return }
            if !loggedIn {
                self.statusLabel.stringValue = "Not logged in. Login first."
                return
            }
            self.statusLabel.stringValue = "Loading..."
            NeteaseAPIClient.shared.getUserId { [weak self] result in
                switch result {
                case .success(let uid):
                    self?.uid = uid
                    self?.statusLabel.stringValue = "Loading playlists..."
                    self?.loadPlaylists(uid: uid)
                case .failure(let err):
                    self?.statusLabel.stringValue = "Error: \(err)"
                }
            }
        }
    }

    // MARK: - Data

    private func loadPlaylists(uid: Int) {
        let group = DispatchGroup()
        var playlistError: String?

        group.enter()
        NeteaseAPIClient.shared.getUserPlaylists(uid: uid) { [weak self] result in
            switch result {
            case .success(let list):
                self?.playlists = list
            case .failure(let err):
                playlistError = "\(err)"
            }
            group.leave()
        }

        group.enter()
        NeteaseAPIClient.shared.getLikedSongs(uid: uid) { [weak self] result in
            if case .success(let tracks) = result {
                self?.likedSongCount = tracks.count
            }
            group.leave()
        }

        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            if self.playlists.isEmpty, let err = playlistError {
                self.statusLabel.stringValue = "Error: \(err)"
            } else {
                self.statusLabel.stringValue = "\(self.playlists.count) playlists, \(self.likedSongCount) liked"
            }
            self.tableView.reloadData()
        }
    }

    // MARK: - UI

    private func buildUI(window: NSWindow) {
        guard let contentView = window.contentView else { return }

        let titleLabel = NSTextField(
            frame: NSRect(x: 16, y: 315, width: 200, height: 18))
        titleLabel.stringValue = "Select a playlist to play"
        titleLabel.isEditable = false
        titleLabel.isBordered = false
        titleLabel.backgroundColor = nil
        titleLabel.font = NSFont.boldSystemFont(ofSize: 12)
        contentView.addSubview(titleLabel)

        // Table
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("playlist"))
        column.width = 368
        tableView.addTableColumn(column)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 48
        tableView.headerView = nil

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        contentView.addSubview(scrollView)

        // Buttons
        statusLabel.isEditable = false
        statusLabel.isBordered = false
        statusLabel.backgroundColor = nil
        statusLabel.font = NSFont.systemFont(ofSize: 10)
        statusLabel.textColor = .secondaryLabelColor
        contentView.addSubview(statusLabel)

        selectButton.title = "Select"
        selectButton.bezelStyle = .rounded
        selectButton.target = self
        selectButton.action = #selector(selectPlaylist)
        contentView.addSubview(selectButton)

        cancelButton.title = "✕"
        cancelButton.bezelStyle = .inline
        cancelButton.isBordered = false
        cancelButton.target = self
        cancelButton.action = #selector(cancelBrowsing)
        contentView.addSubview(cancelButton)
    }

    // MARK: - TableView

    func numberOfRows(in tableView: NSTableView) -> Int {
        return 1 + playlists.count  // +1 for Liked Songs
    }

    func tableView(
        _ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int
    ) -> NSView? {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 48))

        let imgView = NSImageView(frame: NSRect(x: 4, y: 8, width: 32, height: 32))
        imgView.imageScaling = .scaleProportionallyUpOrDown
        view.addSubview(imgView)

        let titleField = NSTextField(frame: NSRect(x: 42, y: 26, width: 240, height: 16))
        titleField.isEditable = false
        titleField.isBordered = false
        titleField.backgroundColor = nil
        titleField.font = NSFont.systemFont(ofSize: 12)
        view.addSubview(titleField)

        let countField = NSTextField(frame: NSRect(x: 42, y: 8, width: 200, height: 14))
        countField.isEditable = false
        countField.isBordered = false
        countField.backgroundColor = nil
        countField.font = NSFont.systemFont(ofSize: 10)
        countField.textColor = .secondaryLabelColor
        view.addSubview(countField)

        if row == 0 {
            titleField.stringValue = "♥ Liked Songs"
            countField.stringValue = "\(likedSongCount) tracks"
            imgView.image = heartImage(size: 32)
        } else {
            let pl = playlists[row - 1]
            titleField.stringValue = pl.name
            countField.stringValue = "\(pl.trackCount) tracks"

            if let cached = coverCache.object(forKey: NSNumber(value: pl.id)) {
                imgView.image = cached
            } else {
                imgView.image = nil
                loadCover(urlStr: pl.coverImgURL, playlistId: pl.id) { [weak self] image in
                    self?.coverCache.setObject(image, forKey: NSNumber(value: pl.id))
                    tableView.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integer: 0))
                }
            }
        }

        return view
    }

    private func loadCover(
        urlStr: String, playlistId: Int,
        completion: @escaping (NSImage) -> Void
    ) {
        guard let url = URL(string: urlStr) else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            if let data, let image = NSImage(data: data) {
                DispatchQueue.main.async { completion(image) }
            }
        }.resume()
    }

    private func heartImage(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        NSColor.systemRed.setFill()
        let path = NSBezierPath()
        // Simple heart-like path
        path.appendArc(
            withCenter: NSPoint(x: 10, y: 22), radius: 8, startAngle: 180,
            endAngle: 0, clockwise: true)
        path.appendArc(
            withCenter: NSPoint(x: 22, y: 22), radius: 8, startAngle: 180,
            endAngle: 0, clockwise: true)
        path.line(to: NSPoint(x: 16, y: 6))
        path.close()
        path.fill()
        image.unlockFocus()
        return image
    }

    // MARK: - Actions

    @objc private func selectPlaylist() {
        let selectedRow = tableView.selectedRow
        guard selectedRow >= 0 else { return }

        statusLabel.stringValue = "Loading tracks..."

        let completion: (Result<[NeteaseTrack], NeteaseError>) -> Void = {
            [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let tracks):
                    guard !tracks.isEmpty else {
                        self?.statusLabel.stringValue = "No tracks found"
                        return
                    }
                    // Shuffle for variety
                    let shuffled = tracks.shuffled()
                    NotificationCenter.default.post(
                        name: .neteasePlaylistSelected,
                        object: nil,
                        userInfo: ["tracks": shuffled])
                    self?.window?.close()
                case .failure(let err):
                    self?.statusLabel.stringValue = "Error: \(err)"
                }
            }
        }

        if selectedRow == 0 {
            NeteaseAPIClient.shared.getLikedSongs(
                uid: uid, completion: completion)
        } else {
            let pl = playlists[selectedRow - 1]
            NeteaseAPIClient.shared.getPlaylistTracks(
                playlistId: pl.id, completion: completion)
        }
    }

    @objc private func cancelBrowsing() {
        window?.close()
    }
}
