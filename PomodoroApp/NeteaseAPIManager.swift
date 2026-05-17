import Foundation

class NeteaseAPIManager {
    static let shared = NeteaseAPIManager()

    private(set) var isRunning = false
    private var process: Process?
    private var didRestart = false

    var baseURL: URL { URL(string: "http://localhost:3000")! }

    // Common Node.js install paths on macOS
    private let nodePaths = [
        "/usr/local/bin/node",
        "/opt/homebrew/bin/node",
        "/opt/local/bin/node",
    ]

    private let npxPaths = [
        "/usr/local/bin/npx",
        "/opt/homebrew/bin/npx",
        "/opt/local/bin/npx",
    ]

    private let pathDirs = [
        "/usr/local/bin",
        "/opt/homebrew/bin",
        "/opt/local/bin",
        "/usr/bin",
        "/bin",
    ]

    private lazy var resolvedNodePath: String? = {
        for path in nodePaths where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }()

    private lazy var resolvedNpxPath: String? = {
        for path in npxPaths where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }()

    func start(completion: @escaping (Bool) -> Void) {
        guard !isRunning else { completion(true); return }

        guard resolvedNodePath != nil, resolvedNpxPath != nil else {
            print("NeteaseAPIManager: Node.js not found. Install from https://nodejs.org")
            completion(false)
            return
        }

        healthCheck { [weak self] alive in
            if alive {
                self?.isRunning = true
                completion(true)
                return
            }
            self?.launchProcess(completion: completion)
        }
    }

    func stop() {
        process?.terminate()
        process = nil
        isRunning = false
    }

    // MARK: - Private

    private func buildEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let existingPath = env["PATH"] ?? ""
        let extraPaths = pathDirs.joined(separator: ":")
        env["PATH"] = extraPaths + ":" + existingPath
        return env
    }

    private func launchProcess(completion: @escaping (Bool) -> Void) {
        guard let npxPath = resolvedNpxPath else {
            completion(false)
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: npxPath)
        proc.arguments = ["--yes", "NeteaseCloudMusicApi@latest"]
        proc.environment = buildEnvironment()
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        proc.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRunning = false
                self.process = nil
                if !self.didRestart {
                    self.didRestart = true
                    self.launchProcess { success in
                        if !success { self.didRestart = false }
                    }
                }
            }
        }

        do {
            try proc.run()
            process = proc
            didRestart = false

            var attempts = 0
            func check() {
                self.healthCheck { alive in
                    if alive {
                        self.isRunning = true
                        completion(true)
                    } else if attempts < 120 {
                        attempts += 1
                        let delay = attempts < 10 ? 0.5 : 1.0
                        DispatchQueue.main.asyncAfter(
                            deadline: .now() + delay, execute: check)
                    } else {
                        proc.terminate()
                        self.process = nil
                        print("NeteaseAPIManager: timed out")
                        completion(false)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: check)

        } catch {
            print("NeteaseAPIManager: failed to launch: \(error)")
            completion(false)
        }
    }

    private func healthCheck(completion: @escaping (Bool) -> Void) {
        var request = URLRequest(url: baseURL)
        request.timeoutInterval = 2
        URLSession.shared.dataTask(with: request) { _, response, _ in
            DispatchQueue.main.async {
                if let httpResponse = response as? HTTPURLResponse {
                    completion(httpResponse.statusCode == 200)
                } else {
                    completion(false)
                }
            }
        }.resume()
    }
}
