import AppKit
import Foundation
import Observation

/// Lightweight focus countdown timer. Runs a single sleep loop only while active,
/// keeping idle CPU usage at 0%.
@MainActor
@Observable
final class FocusTimer {
    enum State: Equatable {
        case idle, running, paused, finished
    }

    static let presetsMinutes = [5, 15, 25, 45]
    private static let finishedBannerDuration: Duration = .seconds(4)

    private(set) var state: State = .idle
    private(set) var totalSeconds = 0
    private(set) var remainingSeconds = 0

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onFinish: (() -> Void)?

    @ObservationIgnored private var endDate: Date?
    @ObservationIgnored private var loopTask: Task<Void, Never>?

    var isActive: Bool {
        state == .running || state == .paused
    }

    var shouldShowWing: Bool {
        state != .idle
    }

    var formattedRemaining: String {
        let clamped = max(remainingSeconds, 0)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return min(max(Double(totalSeconds - remainingSeconds) / Double(totalSeconds), 0), 1)
    }

    func start(minutes: Int) {
        let seconds = max(minutes, 1) * 60
        cancelLoop()
        totalSeconds = seconds
        remainingSeconds = seconds
        endDate = Date().addingTimeInterval(TimeInterval(seconds))
        state = .running
        startLoop()
        onChange?()
    }

    func togglePause() {
        switch state {
        case .running:
            syncRemainingFromClock()
            cancelLoop()
            endDate = nil
            state = .paused
            onChange?()
        case .paused:
            guard remainingSeconds > 0 else {
                reset()
                return
            }
            endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
            state = .running
            startLoop()
            onChange?()
        case .idle, .finished:
            break
        }
    }

    func addMinutes(_ minutes: Int) {
        guard isActive else {
            start(minutes: minutes)
            return
        }
        let extra = minutes * 60
        totalSeconds += extra
        remainingSeconds += extra
        if let endDate {
            self.endDate = endDate.addingTimeInterval(TimeInterval(extra))
        }
        onChange?()
    }

    func reset() {
        cancelLoop()
        endDate = nil
        totalSeconds = 0
        remainingSeconds = 0
        state = .idle
        onChange?()
    }

    func shutdown() {
        cancelLoop()
    }

    private func startLoop() {
        cancelLoop()
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self, self.state == .running else { return }
                self.tick()
                if self.state != .running { return }
            }
        }
    }

    private func tick() {
        syncRemainingFromClock()
        if remainingSeconds <= 0 {
            completeTimer()
        }
    }

    private func syncRemainingFromClock() {
        guard let endDate else { return }
        let left = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
        if left != remainingSeconds {
            remainingSeconds = left
            onChange?()
        }
    }

    private func completeTimer() {
        cancelLoop()
        endDate = nil
        remainingSeconds = 0
        state = .finished
        if (NSSound(named: "Glass") ?? NSSound(named: "Ping"))?.play() != true {
            NSSound.beep()
        }
        onChange?()
        onFinish?()

        loopTask = Task { [weak self] in
            try? await Task.sleep(for: Self.finishedBannerDuration)
            guard !Task.isCancelled, let self, self.state == .finished else { return }
            self.reset()
        }
    }

    private func cancelLoop() {
        loopTask?.cancel()
        loopTask = nil
    }
}
