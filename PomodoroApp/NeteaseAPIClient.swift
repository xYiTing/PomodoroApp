import Foundation

// MARK: - Data Models

struct NeteaseTrack {
    let id: Int
    let name: String
    let artists: String
    let album: String
    let duration: Int
}

struct NeteasePlaylist {
    let id: Int
    let name: String
    let trackCount: Int
    let coverImgURL: String
}

enum QRStatus {
    case waiting
    case scanned
    case succeeded(String)
    case expired
}

enum NeteaseError: Error {
    case notRunning
    case notLoggedIn
    case networkError(Error)
    case apiError(String)
}

// MARK: - API Client

class NeteaseAPIClient {
    static let shared = NeteaseAPIClient()

    private var baseURL: URL { NeteaseAPIManager.shared.baseURL }
    private var session: URLSession = {
        let config = URLSessionConfiguration.default
        return URLSession(configuration: config)
    }()

    // MARK: - Auth

    func getQRKey(completion: @escaping (Result<String, NeteaseError>) -> Void) {
        get("/login/qr/key") { result in
            switch result {
            case .success(let json):
                if let data = json["data"] as? [String: Any],
                   let key = data["unikey"] as? String
                {
                    completion(.success(key))
                } else {
                    completion(.failure(.apiError("missing unikey")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    func getQRImage(
        key: String, completion: @escaping (Result<Data, NeteaseError>) -> Void
    ) {
        get("/login/qr/create?key=\(key)&qrimg=true") { result in
            switch result {
            case .success(let json):
                if let data = json["data"] as? [String: Any],
                   var b64 = data["qrimg"] as? String
                {
                    // Strip data URI prefix if present
                    if b64.hasPrefix("data:") {
                        b64 = String(b64.split(separator: ",", maxSplits: 1).last ?? "")
                    }
                    guard let imageData = Data(base64Encoded: b64) else {
                        completion(.failure(.apiError("invalid base64")))
                        return
                    }
                    completion(.success(imageData))
                } else {
                    completion(.failure(.apiError("missing qrimg")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    func checkQRStatus(
        key: String, completion: @escaping (Result<QRStatus, NeteaseError>) -> Void
    ) {
        get("/login/qr/check?key=\(key)&timestamp=\(Int(Date().timeIntervalSince1970 * 1000))") {
            result in
            switch result {
            case .success(let json):
                guard let code = json["code"] as? Int else {
                    completion(.failure(.apiError("invalid response")))
                    return
                }
                switch code {
                case 801: completion(.success(.waiting))
                case 802: completion(.success(.scanned))
                case 803:
                    let cookie =
                        (json["cookie"] as? String) ?? ""
                    completion(.success(.succeeded(cookie)))
                case 800: completion(.success(.expired))
                default: completion(.failure(.apiError("qr code \(code)")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    func checkLoginStatus(completion: @escaping (Bool) -> Void) {
        get("/login/status") { result in
            switch result {
            case .success(let json):
                if let data = json["data"] as? [String: Any] {
                    // Only profile being non-null means real login
                    // account.id exists even for anonymous users
                    if let profile = data["profile"] as? [String: Any],
                       profile["userId"] is Int { completion(true); return }
                    // Also check if cookies exist in storage
                    if self.hasMusicUCookie() { completion(true); return }
                }
                completion(false)
            case .failure:
                completion(false)
            }
        }
    }

    private func hasMusicUCookie() -> Bool {
        guard let cookies = HTTPCookieStorage.shared.cookies(for: baseURL)
        else { return false }
        return cookies.contains(where: { $0.name == "MUSIC_U" && !$0.value.isEmpty })
    }

    // MARK: - User

    func getUserId(completion: @escaping (Result<Int, NeteaseError>) -> Void) {
        fetchAccount { _, uid, _ in
            if let uid {
                completion(.success(uid))
            } else {
                completion(.failure(.apiError("not logged in")))
            }
        }
    }

    func getNickname(completion: @escaping (Result<String, NeteaseError>) -> Void) {
        fetchAccount { nick, _, _ in
            completion(.success(nick ?? "NetEase User"))
        }
    }

    private func fetchAccount(
        completion: @escaping (String?, Int?, Bool) -> Void
    ) {
        get("/user/account") { result in
            switch result {
            case .success(let json):
                let profile = json["profile"] as? [String: Any]
                let account = json["account"] as? [String: Any]
                let nick = profile?["nickname"] as? String
                    ?? account?["userName"] as? String
                let uid = profile?["userId"] as? Int
                    ?? account?["id"] as? Int
                let isAnon = (account?["anonimousUser"] as? Bool) ?? false
                completion(nick, isAnon ? nil : uid, isAnon)
            case .failure:
                completion(nil, nil, true)
            }
        }
    }

    // MARK: - Playlists

    func getUserPlaylists(
        uid: Int, completion: @escaping (Result<[NeteasePlaylist], NeteaseError>) -> Void
    ) {
        get("/user/playlist?uid=\(uid)") { result in
            switch result {
            case .success(let json):
                if let data = json["playlist"] as? [[String: Any]] {
                    let playlists = data.compactMap { item -> NeteasePlaylist? in
                        guard let id = item["id"] as? Int,
                            let name = item["name"] as? String
                        else { return nil }
                        return NeteasePlaylist(
                            id: id,
                            name: name,
                            trackCount: item["trackCount"] as? Int ?? 0,
                            coverImgURL: item["coverImgUrl"] as? String ?? ""
                        )
                    }
                    completion(.success(playlists))
                } else {
                    completion(.failure(.apiError("missing playlists")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    func getLikedSongs(
        uid: Int, completion: @escaping (Result<[NeteaseTrack], NeteaseError>) -> Void
    ) {
        get("/likelist?uid=\(uid)") { result in
            switch result {
            case .success(let json):
                if let ids = json["ids"] as? [Int] {
                    if ids.isEmpty {
                        completion(.success([]))
                        return
                    }
                    self.getTrackDetail(ids: ids, completion: completion)
                } else {
                    completion(.failure(.apiError("missing liked ids")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    func getPlaylistTracks(
        playlistId: Int, completion: @escaping (Result<[NeteaseTrack], NeteaseError>) -> Void
    ) {
        get("/playlist/detail?id=\(playlistId)") { result in
            switch result {
            case .success(let json):
                if let playlist = json["playlist"] as? [String: Any],
                   let tracks = playlist["tracks"] as? [[String: Any]]
                {
                    completion(.success(tracks.compactMap(self.parseTrack)))
                } else {
                    completion(.failure(.apiError("missing tracks")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    // MARK: - Playback

    func getSongURL(
        trackId: Int, completion: @escaping (Result<URL, NeteaseError>) -> Void
    ) {
        // Try v1 first, fallback to older endpoint
        func tryV1() {
            get("/song/url/v1?id=\(trackId)&level=exhigh") { result in
                switch result {
                case .success(let json):
                    if let url = self.extractURL(from: json) {
                        completion(.success(url))
                    } else {
                        tryStandard()
                    }
                case .failure:
                    tryStandard()
                }
            }
        }

        func tryStandard() {
            get("/song/url?id=\(trackId)&br=320000") { result in
                switch result {
                case .success(let json):
                    if let url = self.extractURL(from: json) {
                        completion(.success(url))
                    } else {
                        completion(.failure(.apiError("no stream url")))
                    }
                case .failure(let err):
                    completion(.failure(err))
                }
            }
        }

        tryV1()
    }

    private func extractURL(from json: [String: Any]) -> URL? {
        guard let data = json["data"] as? [[String: Any]],
              let first = data.first
        else { return nil }
        let urlValue = first["url"]
        if urlValue is NSNull { return nil }
        guard let urlStr = urlValue as? String, !urlStr.isEmpty,
              let url = URL(string: urlStr)
        else { return nil }
        return url
    }

    // MARK: - Cookie Persistence

    func saveCookies() {
        guard let cookies = HTTPCookieStorage.shared.cookies(for: baseURL)
        else { return }
        let props = cookies.map { $0.properties ?? [:] }
        UserDefaults.standard.set(props, forKey: "netease_cookies")
    }

    func loadCookies() {
        guard let props = UserDefaults.standard.array(forKey: "netease_cookies")
            as? [[HTTPCookiePropertyKey: Any]]
        else { return }
        let cookies = props.compactMap(HTTPCookie.init)
        for cookie in cookies {
            HTTPCookieStorage.shared.setCookie(cookie)
        }
    }

    func clearCookies() {
        guard let cookies = HTTPCookieStorage.shared.cookies(for: baseURL)
        else { return }
        for cookie in cookies {
            HTTPCookieStorage.shared.deleteCookie(cookie)
        }
        UserDefaults.standard.removeObject(forKey: "netease_cookies")
    }

    // MARK: - Private Helpers

    private func get(
        _ path: String, completion: @escaping (Result<[String: Any], NeteaseError>) -> Void
    ) {
        guard NeteaseAPIManager.shared.isRunning else {
            completion(.failure(.notRunning))
            return
        }
        guard let url = URL(string: path, relativeTo: baseURL) else {
            completion(.failure(.apiError("bad url")))
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        session.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                if let error {
                    completion(.failure(.networkError(error)))
                    return
                }
                guard let data,
                    let json = try? JSONSerialization.jsonObject(with: data)
                        as? [String: Any]
                else {
                    completion(.failure(.apiError("bad json")))
                    return
                }
                if let code = json["code"] as? Int, code != 200, code != 803 {
                    completion(.failure(.apiError("api code \(code)")))
                    return
                }
                completion(.success(json))
            }
        }.resume()
    }

    private func getTrackDetail(
        ids: [Int], completion: @escaping (Result<[NeteaseTrack], NeteaseError>) -> Void
    ) {
        let idStr = ids.map(String.init).joined(separator: ",")
        get("/song/detail?ids=\(idStr)") { result in
            switch result {
            case .success(let json):
                if let songs = json["songs"] as? [[String: Any]] {
                    let tracks = songs.compactMap(self.parseTrack)
                    completion(.success(tracks))
                } else {
                    completion(.failure(.apiError("missing song details")))
                }
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }

    private func parseTrack(_ item: [String: Any]) -> NeteaseTrack? {
        guard let id = item["id"] as? Int,
            let name = item["name"] as? String
        else { return nil }
        let artists: String = {
            if let ar = item["ar"] as? [[String: Any]] {
                return ar.compactMap { $0["name"] as? String }.joined(
                    separator: ", ")
            }
            return ""
        }()
        let album: String = {
            if let al = item["al"] as? [String: Any],
                let name = al["name"] as? String
            {
                return name
            }
            return ""
        }()
        return NeteaseTrack(
            id: id, name: name, artists: artists, album: album,
            duration: item["dt"] as? Int ?? 0
        )
    }
}
