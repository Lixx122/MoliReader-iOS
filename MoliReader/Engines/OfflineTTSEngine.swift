import Foundation
import AVFoundation
import MediaPlayer
import Observation

@Observable
@MainActor
final class OfflineTTSEngine: NSObject, AVSpeechSynthesizerDelegate {
    var isSpeaking: Bool = false
    var isPaused: Bool = false
    var rate: Float = 0.50
    var sleepDeadline: Date? = nil
    var currentUtterancePreview: String = ""

    private let synthesizer = AVSpeechSynthesizer()
    private var sleepTimer: Timer?
    private var remoteConfigured = false
    var onChapterFinished: (() -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func start(text: String, title: String, author: String, rate: Float) {
        self.rate = rate
        configureAudioSession()
        configureRemoteCommands()
        updateNowPlaying(title: title, author: author, playing: true)

        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        currentUtterancePreview = String(text.prefix(40))

        isSpeaking = true
        isPaused = false
        synthesizer.speak(utterance)
    }

    func togglePause() {
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
            isPaused = false
        } else if synthesizer.isSpeaking {
            synthesizer.pauseSpeaking(at: .word)
            isPaused = true
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        isPaused = false
        cancelSleepTimer()
    }

    /// Wall-clock deadline sleep timer (survives background suspension accurately).
    func setSleepTimer(minutes: Int?) {
        cancelSleepTimer()
        guard let minutes, minutes > 0 else { return }
        let deadline = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepDeadline = deadline
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let d = self.sleepDeadline else { return }
                if Date() >= d {
                    self.stop()
                }
            }
        }
    }

    func cancelSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepDeadline = nil
    }

    var sleepRemainingText: String? {
        guard let d = sleepDeadline else { return nil }
        let rem = max(0, Int(d.timeIntervalSinceNow))
        return String(format: "%02d:%02d", rem / 60, rem % 60)
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    /// P1-8: Register MPRemoteCommandCenter for lockscreen & headphone controls.
    private func configureRemoteCommands() {
        guard !remoteConfigured else { return }
        remoteConfigured = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPaused == true { self?.togglePause() }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isSpeaking == true && self?.isPaused == false { self?.togglePause() }
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onChapterFinished?() }
            return .success
        }
    }

    private func updateNowPlaying(title: String, author: String, playing: Bool) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: author,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
        info[MPMediaItemPropertyAlbumTitle] = "墨璃阅读 · 离线听书"
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.isSpeaking {
                self.isSpeaking = false
                self.isPaused = false
                self.onChapterFinished?()
            }
        }
    }
}
