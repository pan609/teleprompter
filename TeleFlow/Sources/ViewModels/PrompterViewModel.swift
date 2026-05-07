import SwiftUI
import Observation
import Combine

@Observable
final class PrompterViewModel {
    enum PlayState {
        case idle
        case countdown(Int)
        case playing
        case paused
        case finished
    }

    private(set) var playState: PlayState = .idle
    var scrollOffset: CGFloat = 0
    private(set) var progress: CGFloat = 0

    var settings: PrompterSettings
    let script: Script
    let speechService: SpeechRecognitionService

    var totalContentHeight: CGFloat = 0
    var viewportHeight: CGFloat = 0

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var countdownTimer: Timer?
    private var onPlayStarted: (() -> Void)?

    init(script: Script, settings: PrompterSettings) {
        self.script = script
        self.settings = settings
        self.speechService = SpeechRecognitionService()
        self.speechService.setScript(script.content)
    }

    deinit {
        stopDisplayLink()
        countdownTimer?.invalidate()
        speechService.stop()
    }

    var maxScrollOffset: CGFloat {
        max(0, totalContentHeight - viewportHeight * settings.focusLinePosition)
    }

    // MARK: - Controls

    func startWithCountdown() {
        startWithCountdownThen(onStart: nil)
    }

    func startWithCountdownThen(onStart: (() -> Void)?) {
        guard case .idle = playState else { return }
        self.onPlayStarted = onStart

        if settings.countdownSeconds <= 0 {
            startPlaying()
            return
        }

        var remaining = settings.countdownSeconds
        playState = .countdown(remaining)

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            remaining -= 1
            if remaining <= 0 {
                timer.invalidate()
                self.countdownTimer = nil
                self.startPlaying()
            } else {
                self.playState = .countdown(remaining)
            }
        }
    }

    func togglePlayPause() {
        switch playState {
        case .idle:
            startWithCountdown()
        case .countdown:
            countdownTimer?.invalidate()
            countdownTimer = nil
            playState = .idle
        case .playing:
            pause()
        case .paused:
            resume()
        case .finished:
            reset()
            startWithCountdown()
        }
    }

    func reset() {
        stopDisplayLink()
        countdownTimer?.invalidate()
        countdownTimer = nil
        scrollOffset = 0
        progress = 0
        playState = .idle

        if settings.isVoiceSyncEnabled {
            speechService.stop()
        }
    }

    func seekTo(progress: CGFloat) {
        let clamped = max(0, min(1, progress))
        self.progress = clamped
        scrollOffset = maxScrollOffset * clamped
    }

    func adjustSpeed(by delta: CGFloat) {
        settings.scrollSpeed = max(10, min(200, settings.scrollSpeed + delta))
    }

    func cycleSpeedUp() {
        let presets = PrompterSettings.speedPresets
        if let idx = presets.firstIndex(where: { $0.speed > settings.scrollSpeed + 0.5 }) {
            settings.scrollSpeed = presets[idx].speed
        }
    }

    func cycleSpeedDown() {
        let presets = PrompterSettings.speedPresets
        if let idx = presets.lastIndex(where: { $0.speed < settings.scrollSpeed - 0.5 }) {
            settings.scrollSpeed = presets[idx].speed
        }
    }

    var currentSpeedName: String {
        let presets = PrompterSettings.speedPresets
        return presets.min(by: { abs($0.speed - settings.scrollSpeed) < abs($1.speed - settings.scrollSpeed) })?.name ?? "正常"
    }

    // MARK: - Private

    private func startPlaying() {
        playState = .playing
        startDisplayLink()

        onPlayStarted?()
        onPlayStarted = nil

        if settings.isVoiceSyncEnabled {
            Task {
                await speechService.start()
            }
        }
    }

    private func pause() {
        playState = .paused
        stopDisplayLink()

        if settings.isVoiceSyncEnabled {
            speechService.pause()
        }
    }

    private func resume() {
        playState = .playing
        startDisplayLink()

        if settings.isVoiceSyncEnabled {
            speechService.resume()
        }
    }

    private func startDisplayLink() {
        stopDisplayLink()
        lastTimestamp = 0

        let link = CADisplayLink(target: DisplayLinkTarget { [weak self] dt in
            self?.tick(dt: dt)
        }, selector: #selector(DisplayLinkTarget.update(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    private func tick(dt: CFTimeInterval) {
        guard case .playing = playState else { return }
        guard maxScrollOffset > 0 else { return }

        if settings.isVoiceSyncEnabled {
            let targetProgress = Double(speechService.matchedPosition) / Double(max(1, script.content.count))
            let targetOffset = maxScrollOffset * CGFloat(targetProgress)
            let smoothing: CGFloat = 0.05
            scrollOffset += (targetOffset - scrollOffset) * smoothing
        } else {
            scrollOffset += settings.scrollSpeed * CGFloat(dt)
        }

        scrollOffset = min(scrollOffset, maxScrollOffset)
        progress = scrollOffset / maxScrollOffset

        if scrollOffset >= maxScrollOffset {
            playState = .finished
            stopDisplayLink()
            if settings.isVoiceSyncEnabled {
                speechService.stop()
            }
        }
    }
}

/// CADisplayLink cannot directly call closures, so we use a helper target.
private class DisplayLinkTarget {
    let callback: (CFTimeInterval) -> Void
    private var lastTimestamp: CFTimeInterval = 0

    init(callback: @escaping (CFTimeInterval) -> Void) {
        self.callback = callback
    }

    @objc func update(_ link: CADisplayLink) {
        if lastTimestamp == 0 {
            lastTimestamp = link.timestamp
            return
        }
        let dt = link.timestamp - lastTimestamp
        lastTimestamp = link.timestamp
        callback(dt)
    }
}
