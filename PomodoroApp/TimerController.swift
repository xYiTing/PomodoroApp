import Foundation

enum PomodoroPhase: String {
    case work = "Working"
    case shortBreak = "Short Break"
    case longBreak = "Long Break"
}

enum TimerState {
    case idle, running, paused
}

protocol TimerControllerDelegate: AnyObject {
    func timerDidTick(controller: TimerController)
    func timerDidFinish(controller: TimerController)
    func timerDidChangeState(controller: TimerController)
}

class TimerController {
    weak var delegate: TimerControllerDelegate?

    var workDuration: TimeInterval = 40 * 60
    var shortBreakDuration: TimeInterval = 15 * 60
    var longBreakDuration: TimeInterval = 15 * 60

    private(set) var phase: PomodoroPhase = .work
    private(set) var state: TimerState = .idle
    var remainingSeconds: TimeInterval = 40 * 60
    private(set) var sessionCount: Int = 0

    private var timer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "pomodoro.timer")

    var statusText: String {
        let icon = phase == .work ? "\u{1F345}" : "\u{2615}"
        return "\(icon) \(timeString)"
    }

    var timeString: String {
        let mins = Int(remainingSeconds) / 60
        let secs = Int(remainingSeconds) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func start() {
        guard state != .running else { return }
        if state == .idle {
            remainingSeconds = currentPhaseDuration
        }
        state = .running

        let source = DispatchSource.makeTimerSource(queue: timerQueue)
        source.schedule(deadline: .now() + 1.0, repeating: 1.0)
        source.setEventHandler { [weak self] in
            self?.tick()
        }
        source.resume()
        timer = source

        delegate?.timerDidChangeState(controller: self)
        delegate?.timerDidTick(controller: self)
    }

    func pause() {
        guard state == .running else { return }
        timer?.cancel()
        timer = nil
        state = .paused
        delegate?.timerDidChangeState(controller: self)
    }

    func reset() {
        timer?.cancel()
        timer = nil
        state = .idle
        phase = .work
        remainingSeconds = workDuration
        sessionCount = 0
        delegate?.timerDidChangeState(controller: self)
        delegate?.timerDidTick(controller: self)
    }

    func skip() {
        timer?.cancel()
        timer = nil
        remainingSeconds = 0
        handlePhaseCompletion()
    }

    private func tick() {
        guard state == .running else { return }
        remainingSeconds -= 1
        delegate?.timerDidTick(controller: self)

        if remainingSeconds <= 0 {
            timer?.cancel()
            timer = nil
            handlePhaseCompletion()
        }
    }

    private var currentPhaseDuration: TimeInterval {
        switch phase {
        case .work: return workDuration
        case .shortBreak: return shortBreakDuration
        case .longBreak: return longBreakDuration
        }
    }

    private func handlePhaseCompletion() {
        delegate?.timerDidFinish(controller: self)

        switch phase {
        case .work:
            sessionCount += 1
            if sessionCount % 4 == 0 {
                phase = .longBreak
                remainingSeconds = longBreakDuration
            } else {
                phase = .shortBreak
                remainingSeconds = shortBreakDuration
            }
        case .shortBreak, .longBreak:
            phase = .work
            remainingSeconds = workDuration
        }

        state = .idle
        delegate?.timerDidChangeState(controller: self)
        delegate?.timerDidTick(controller: self)
        start()
    }
}
