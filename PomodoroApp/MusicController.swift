import AVFoundation

enum MusicPreset: String, CaseIterable {
    case calmPiano = "Calm Piano"
    case deepFocus = "Deep Focus"
    case gentleWaves = "Gentle Waves"
    case neteaseCloud = "NetEase Cloud Music"
}

class MusicController {
    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private(set) var isPlaying = false

    // NetEase streaming
    private var streamPlayer: AVPlayer?
    private var neteaseTracks: [NeteaseTrack] = []
    private var neteaseCurrentIndex: Int = 0
    private var neteaseFetchAttempts: Int = 0
    private var endObserver: NSObjectProtocol?

    var currentTrack: NeteaseTrack? {
        guard currentPreset == .neteaseCloud, !neteaseTracks.isEmpty else {
            return nil
        }
        return neteaseTracks[neteaseCurrentIndex]
    }

    private var _volume: Float = 0.40
    var volume: Float {
        get { _volume }
        set {
            _volume = newValue
            if currentPreset == .neteaseCloud {
                streamPlayer?.volume = newValue
            } else {
                engine?.mainMixerNode.outputVolume = newValue
            }
        }
    }

    var currentPreset: MusicPreset = .calmPiano

    // MARK: - Public API

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func play() {
        guard !isPlaying else { return }
        if currentPreset == .neteaseCloud {
            guard !neteaseTracks.isEmpty else { return }
            playNetease()
        } else {
            if engine == nil { setupEngine() }
            playerNode?.play()
        }
        isPlaying = true
        postStateChange()
    }

    func pause() {
        if currentPreset == .neteaseCloud {
            streamPlayer?.pause()
        } else {
            playerNode?.pause()
        }
        isPlaying = false
        postStateChange()
    }

    private func postStateChange() {
        NotificationCenter.default.post(
            name: .musicStateChanged, object: nil)
    }

    func switchPreset(_ preset: MusicPreset) {
        guard preset != currentPreset else { return }
        let wasPlaying = isPlaying

        // Stop current engine/streamer
        if currentPreset == .neteaseCloud {
            stopNeteasePlayer()
        } else {
            stopEngine()
        }

        currentPreset = preset
        if wasPlaying { play() }
    }

    func nextTrack() {
        guard currentPreset == .neteaseCloud, !neteaseTracks.isEmpty else { return }
        let wasPlaying = isPlaying
        stopNeteasePlayer()
        neteaseCurrentIndex = (neteaseCurrentIndex + 1) % neteaseTracks.count
        neteaseFetchAttempts = 0
        if wasPlaying { playNetease() }
    }

    // MARK: - NetEase playlist

    func setNeteasePlaylist(tracks: [NeteaseTrack]) {
        let wasPlaying = isPlaying && currentPreset == .neteaseCloud
        if wasPlaying { stopNeteasePlayer() }
        neteaseTracks = tracks
        neteaseCurrentIndex = 0
        neteaseFetchAttempts = 0
        if currentPreset == .neteaseCloud && wasPlaying { playNetease() }
    }

    // MARK: - NetEase playback

    private func playNetease() {
        guard !neteaseTracks.isEmpty else { return }

        if neteaseFetchAttempts >= neteaseTracks.count || neteaseFetchAttempts >= 20 {
            print("MusicController: all tracks failed — no playable URLs")
            isPlaying = false
            return
        }

        let track = neteaseTracks[neteaseCurrentIndex]
        print("MusicController: fetching URL for \(track.name) - \(track.artists)")

        NeteaseAPIClient.shared.getSongURL(trackId: track.id) { [weak self] result in
            guard let self, self.currentPreset == .neteaseCloud else { return }
            switch result {
            case .success(let url):
                print("MusicController: got url, playing...")
                self.neteaseFetchAttempts = 0
                let player = AVPlayer(url: url)
                player.volume = self._volume
                player.play()
                self.streamPlayer = player

                self.endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime,
                    object: player.currentItem,
                    queue: .main
                ) { [weak self] _ in
                    self?.nextTrack()
                }
            case .failure(let err):
                print("MusicController: URL fetch failed: \(err)")
                self.neteaseFetchAttempts += 1
                DispatchQueue.main.async {
                    self.skipToNextOnFailure()
                }
            }
        }
    }

    private func skipToNextOnFailure() {
        neteaseCurrentIndex = (neteaseCurrentIndex + 1) % neteaseTracks.count
        if isPlaying { playNetease() }
    }

    private func stopNeteasePlayer() {
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
            endObserver = nil
        }
        streamPlayer?.pause()
        streamPlayer = nil
    }

    // MARK: - Ambient engine

    private func stopEngine() {
        playerNode?.stop()
        engine?.stop()
        engine = nil
        playerNode = nil
    }

    private func setupEngine() {
        let engine = AVAudioEngine()
        let playerNode = AVAudioPlayerNode()
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: 44100, channels: 2,
            interleaved: false)!
        let buffer = generateBuffer(format: format, preset: currentPreset)

        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = _volume
        playerNode.volume = 1.0

        do {
            try engine.start()
            playerNode.scheduleBuffer(buffer, at: nil, options: .loops)
            playerNode.play()
        } catch {
            print("MusicController: \(error)")
            return
        }

        self.engine = engine
        self.playerNode = playerNode
    }

    // MARK: - Buffer generation

    private struct TonalPreset {
        let loopDuration: Float
        let noteDuration: Float
        let fadeDuration: Float
        let melody: [Float]
        let bass: [Float]
        let melAmp: Float
        let bassAmp: Float
        let harmonics: [(multiplier: Float, amplitude: Float)]
    }

    private func generateBuffer(format: AVAudioFormat, preset: MusicPreset) -> AVAudioPCMBuffer {
        switch preset {
        case .calmPiano:
            return generateTonalBuffer(format: format, config: TonalPreset(
                loopDuration: 16.0, noteDuration: 2.0, fadeDuration: 0.5,
                melody: [261.63, 293.66, 329.63, 392.00, 440.00, 392.00, 329.63, 293.66],
                bass: [130.81, 130.81, 164.81, 196.00, 220.00, 196.00, 164.81, 146.83],
                melAmp: 0.10, bassAmp: 0.06,
                harmonics: [(2.0, 0.04), (1.5, 0.025)]))
        case .deepFocus:
            return generateTonalBuffer(format: format, config: TonalPreset(
                loopDuration: 20.0, noteDuration: 2.5, fadeDuration: 0.9,
                melody: [130.81, 155.56, 174.61, 196.00, 233.08, 196.00, 174.61, 155.56],
                bass: [65.41, 77.78, 87.31, 98.00, 116.54, 98.00, 87.31, 77.78],
                melAmp: 0.07, bassAmp: 0.08, harmonics: []))
        case .gentleWaves: return generateGentleWaves(format: format)
        case .neteaseCloud:
            fatalError("generateBuffer should not be called for .neteaseCloud")
        }
    }

    private func generateTonalBuffer(format: AVAudioFormat, config: TonalPreset) -> AVAudioPCMBuffer {
        let sampleRate = Float(format.sampleRate)
        let frameCapacity = AVAudioFrameCount(config.loopDuration * sampleRate)

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCapacity)
        else { fatalError("MusicController: could not create buffer") }

        let left = buffer.floatChannelData![0]
        let right = buffer.floatChannelData![1]

        for frame in 0..<Int(frameCapacity) {
            let t = Float(frame) / sampleRate
            let noteIndex = min(Int(t / config.noteDuration), config.melody.count - 1)
            let noteTime = t - Float(noteIndex) * config.noteDuration

            var env: Float = 1.0
            if noteTime < config.fadeDuration { env = noteTime / config.fadeDuration }
            else if noteTime > config.noteDuration - config.fadeDuration { env = (config.noteDuration - noteTime) / config.fadeDuration }

            let freq = config.melody[noteIndex]
            var melSample = sin(2 * .pi * freq * t) * config.melAmp
            for h in config.harmonics {
                melSample += sin(2 * .pi * freq * h.multiplier * t) * h.amplitude
            }
            let bassSample = sin(2 * .pi * config.bass[noteIndex] * t) * config.bassAmp
            let value = (melSample + bassSample) * env

            left[frame] = value
            right[frame] = value
        }

        buffer.frameLength = frameCapacity
        return buffer
    }

    private func generateGentleWaves(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let sampleRate = Float(format.sampleRate)
        let loopDuration: Float = 12.0
        let frameCapacity = AVAudioFrameCount(loopDuration * sampleRate)

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCapacity)
        else { fatalError("MusicController: could not create buffer") }

        let left = buffer.floatChannelData![0]
        let right = buffer.floatChannelData![1]

        var prevL: Float = 0
        var prevR: Float = 0

        for frame in 0..<Int(frameCapacity) {
            let t = Float(frame) / sampleRate
            let lfo = (sin(2 * .pi * t / 6.0) + 1.0) / 2.0
            let noiseL = Float.random(in: -1...1) * 0.08
            let noiseR = Float.random(in: -1...1) * 0.08
            prevL = prevL * 0.97 + noiseL * 0.03
            prevR = prevR * 0.97 + noiseR * 0.03
            let amplitude = 0.06 + lfo * 0.10
            left[frame] = prevL * amplitude
            right[frame] = prevR * amplitude
        }

        let fadeLen = Int(0.5 * sampleRate)
        for i in 0..<fadeLen {
            let fadeIn = Float(i) / Float(fadeLen)
            let fadeOut = 1.0 - fadeIn
            let tail = Int(frameCapacity) - fadeLen + i
            left[i] *= fadeIn; right[i] *= fadeIn
            left[tail] *= fadeOut; right[tail] *= fadeOut
        }

        buffer.frameLength = frameCapacity
        return buffer
    }
}
