import Foundation
import AVFoundation

protocol MetroAudioEngineDelegate: AnyObject {
    func audioEngineDidFinishCurrentTrack()
    func audioEngineDidTransitionCrossfade()
    func audioEngineDidPauseExternally()
}

/// Unified iOS 15 Audio Engine:
/// - Sandbox `file://` audio plays through `AVAudioEngine` (dual `AVAudioPlayerNode` for gapless & crossfade,
///   `AVAudioUnitTimePitch` for speed/pitch, `AVAudioUnitEQ` 10-band EQ, ReplayGain attenuation, play/pause fade).
/// - iTunes `ipod-library://` audio plays via `AVPlayer` with `AVAudioSession` playback, ReplayGain volume,
///   and playback rate support (plus automatic seamless switching between Sandbox & iTunes tracks!).
final class MetroAudioEngine {
    static let eqFrequencies: [Float] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

    weak var delegate: MetroAudioEngineDelegate?

    private let engine = AVAudioEngine()
    private let playerNodeA = AVAudioPlayerNode()
    private let playerNodeB = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 10)
    private let mixerA = AVAudioMixerNode()
    private let mixerB = AVAudioMixerNode()

    private var usingNodeA = true
    private var activeAudioFile: AVAudioFile?
    private var seekFrameOffset: AVAudioFramePosition = 0
    private var currentTrackGeneration: UInt64 = 0

    // Fallback AVPlayer for iTunes `ipod-library://` URLs
    private var avPlayer: AVPlayer?
    private var avPlayerEndObserver: NSObjectProtocol?
    private var isUsingAVPlayer = false

    private var fadeTimer: DispatchSourceTimer?
    private var crossfadeTimer: DispatchSourceTimer?
    private var isCrossfading = false
    private var currentReplayGain: Float = 1.0
    private var requestedVolume: Float = 1.0
    private var pausedByInterruption = false

    private(set) var isPlaying = false
    private(set) var durationSeconds: TimeInterval = 0

    private var activeNode: AVAudioPlayerNode { usingNodeA ? playerNodeA : playerNodeB }
    private var inactiveNode: AVAudioPlayerNode { usingNodeA ? playerNodeB : playerNodeA }
    private var activeMixer: AVAudioMixerNode { usingNodeA ? mixerA : mixerB }
    private var inactiveMixer: AVAudioMixerNode { usingNodeA ? mixerB : mixerA }

    init() {
        setupAudioSession()
        setupEngineGraph()
        observeSystemNotifications()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        stop()
    }

    private func setupAudioSession() {
        activateAudioSession()
    }

    func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
            try session.setActive(true)
        } catch {
            do {
                try session.setCategory(.playback, mode: .default)
                try session.setActive(true)
            } catch {
                // Ignored on simulator without audio hardware
            }
        }
    }

    private func setupEngineGraph() {
        engine.attach(playerNodeA)
        engine.attach(playerNodeB)
        engine.attach(mixerA)
        engine.attach(mixerB)
        engine.attach(timePitch)
        engine.attach(eqNode)

        for (i, freq) in Self.eqFrequencies.enumerated() {
            let band = eqNode.bands[i]
            band.filterType = .parametric
            band.frequency = freq
            band.bandwidth = 1.0
            band.gain = 0.0
            band.bypass = false
        }
        eqNode.bypass = true

        engine.connect(playerNodeA, to: mixerA, format: nil)
        engine.connect(playerNodeB, to: mixerB, format: nil)
        engine.connect(mixerA, to: timePitch, format: nil)
        engine.connect(mixerB, to: timePitch, format: nil)
        engine.connect(timePitch, to: eqNode, format: nil)
        engine.connect(eqNode, to: engine.mainMixerNode, format: nil)
    }

    private func ensureEngineRunning() {
        if !engine.isRunning {
            do {
                try AVAudioSession.sharedInstance().setActive(true)
                try engine.start()
            } catch {
                // Handled gracefully
            }
        }
    }

    // MARK: - Playback API

    func loadAndPlay(song: Song, startPositionSec: TimeInterval = 0, autoPlay: Bool = true) {
        cancelTimers()
        currentTrackGeneration &+= 1
        let gen = currentTrackGeneration

        activateAudioSession()
        let prefs = PreferencesStore.shared
        currentReplayGain = ReplayGainUtil.shared.multiplier(for: song, mode: prefs.replayGainMode)
        applySpeedPitch(speed: prefs.playbackSpeed, pitch: prefs.playbackPitch)
        applyEqualizer(enabled: prefs.equalizerEnabled, bandsDb: prefs.equalizerBandsDb)

        guard let url = song.fileURL else { return }

        if song.source == .sandbox, let audioFile = try? AVAudioFile(forReading: url) {
            stopAVPlayer()
            isUsingAVPlayer = false
            activeAudioFile = audioFile
            let sr = audioFile.processingFormat.sampleRate
            durationSeconds = sr > 0 ? Double(audioFile.length) / sr : song.durationSeconds

            activeNode.stop()
            inactiveNode.stop()
            ensureEngineRunning()

            let startFrame = AVAudioFramePosition(max(0, startPositionSec) * sr)
            let clampedStart = min(startFrame, max(0, audioFile.length - 1))
            seekFrameOffset = clampedStart
            let remainingFrames = AVAudioFrameCount(max(0, audioFile.length - clampedStart))

            if remainingFrames > 0 {
                activeNode.scheduleSegment(
                    audioFile,
                    startingFrame: clampedStart,
                    frameCount: remainingFrames,
                    at: nil,
                    completionCallbackType: .dataPlayedBack
                ) { [weak self] _ in
                    DispatchQueue.main.async {
                        guard let self = self, self.currentTrackGeneration == gen, !self.isCrossfading else { return }
                        self.isPlaying = false
                        self.delegate?.audioEngineDidFinishCurrentTrack()
                    }
                }
            }

            let targetVol = effectiveVolume
            if autoPlay {
                if prefs.audioFadeDurationMs > 0 {
                    activeMixer.outputVolume = 0
                    activeNode.play()
                    isPlaying = true
                    fadeVolume(mixer: activeMixer, from: 0, to: targetVol, durationMs: prefs.audioFadeDurationMs)
                } else {
                    activeMixer.outputVolume = targetVol
                    activeNode.play()
                    isPlaying = true
                }
            } else {
                activeMixer.outputVolume = targetVol
                isPlaying = false
            }
        } else {
            // iTunes `ipod-library://` URL or exotic codec via AVPlayer
            activeNode.stop()
            inactiveNode.stop()
            activeAudioFile = nil
            isUsingAVPlayer = true
            durationSeconds = song.durationSeconds

            stopAVPlayer()
            let item = AVPlayerItem(url: url)
            let player = AVPlayer(playerItem: item)
            player.automaticallyWaitsToMinimizeStalling = false
            player.preventsDisplaySleepDuringVideoPlayback = false
            player.volume = effectiveVolume
            avPlayer = player

            avPlayerEndObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self] _ in
                guard let self = self, self.currentTrackGeneration == gen else { return }
                self.isPlaying = false
                self.delegate?.audioEngineDidFinishCurrentTrack()
            }

            if startPositionSec > 0 {
                player.seek(to: CMTime(seconds: startPositionSec, preferredTimescale: 1000))
            }
            if autoPlay {
                player.play()
                player.rate = prefs.playbackSpeed
                isPlaying = true
            } else {
                isPlaying = false
            }
        }
    }

    func play() {
        activateAudioSession()
        let prefs = PreferencesStore.shared
        if isUsingAVPlayer {
            avPlayer?.volume = effectiveVolume
            avPlayer?.play()
            avPlayer?.rate = prefs.playbackSpeed
            isPlaying = true
        } else {
            ensureEngineRunning()
            if prefs.audioFadeDurationMs > 0 && !isCrossfading {
                activeMixer.outputVolume = 0
                activeNode.play()
                isPlaying = true
                fadeVolume(mixer: activeMixer, from: 0, to: effectiveVolume, durationMs: prefs.audioFadeDurationMs)
            } else {
                activeMixer.outputVolume = effectiveVolume
                activeNode.play()
                isPlaying = true
            }
        }
    }

    func pause(force: Bool = false) {
        let prefs = PreferencesStore.shared
        if isUsingAVPlayer {
            avPlayer?.pause()
            isPlaying = false
            return
        }
        if !force && prefs.audioFadeDurationMs > 0 && isPlaying && !isCrossfading {
            let startVol = activeMixer.outputVolume
            fadeVolume(mixer: activeMixer, from: startVol, to: 0, durationMs: prefs.audioFadeDurationMs) { [weak self] in
                self?.activeNode.pause()
                self?.isPlaying = false
            }
        } else {
            activeNode.pause()
            inactiveNode.pause()
            isPlaying = false
        }
    }

    func stop() {
        cancelTimers()
        currentTrackGeneration &+= 1
        activeNode.stop()
        inactiveNode.stop()
        stopAVPlayer()
        isPlaying = false
        isCrossfading = false
    }

    func seek(to seconds: TimeInterval) {
        let clamped = max(0, min(durationSeconds, seconds))
        if isUsingAVPlayer {
            avPlayer?.seek(to: CMTime(seconds: clamped, preferredTimescale: 1000), toleranceBefore: .zero, toleranceAfter: .zero)
            return
        }
        guard let audioFile = activeAudioFile else { return }
        let wasPlaying = isPlaying
        currentTrackGeneration &+= 1
        let gen = currentTrackGeneration

        activeNode.stop()
        let sr = audioFile.processingFormat.sampleRate
        let startFrame = AVAudioFramePosition(clamped * sr)
        let clampedStart = min(startFrame, max(0, audioFile.length - 1))
        seekFrameOffset = clampedStart
        let remainingFrames = AVAudioFrameCount(max(0, audioFile.length - clampedStart))

        if remainingFrames > 0 {
            activeNode.scheduleSegment(
                audioFile,
                startingFrame: clampedStart,
                frameCount: remainingFrames,
                at: nil,
                completionCallbackType: .dataPlayedBack
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self = self, self.currentTrackGeneration == gen, !self.isCrossfading else { return }
                    self.isPlaying = false
                    self.delegate?.audioEngineDidFinishCurrentTrack()
                }
            }
        }
        if wasPlaying {
            ensureEngineRunning()
            activeNode.play()
            isPlaying = true
        }
    }

    var currentTimeSeconds: TimeInterval {
        if isUsingAVPlayer {
            guard let t = avPlayer?.currentTime().seconds, t.isFinite else { return 0 }
            return max(0, t)
        }
        guard let file = activeAudioFile,
              let nodeTime = activeNode.lastRenderTime,
              let playerTime = activeNode.playerTime(forNodeTime: nodeTime) else {
            let sr = activeAudioFile?.processingFormat.sampleRate ?? 44100
            return sr > 0 ? Double(seekFrameOffset) / sr : 0
        }
        let sampleRate = file.processingFormat.sampleRate
        guard sampleRate > 0 else { return 0 }
        let currentFrame = seekFrameOffset + playerTime.sampleTime
        return max(0, min(durationSeconds, Double(currentFrame) / sampleRate))
    }

    /// Initiates smooth crossfade to a Sandbox next song when crossfade > 0s.
    func startCrossfade(to nextSong: Song, durationSec: Int) -> Bool {
        guard durationSec > 0, !isCrossfading, !isUsingAVPlayer,
              nextSong.source == .sandbox,
              let nextURL = nextSong.fileURL,
              let nextFile = try? AVAudioFile(forReading: nextURL) else {
            return false
        }

        isCrossfading = true
        let outgoingNode = activeNode
        let outgoingMixer = activeMixer
        let incomingNode = inactiveNode
        let incomingMixer = inactiveMixer

        let prefs = PreferencesStore.shared
        let nextRG = ReplayGainUtil.shared.multiplier(for: nextSong, mode: prefs.replayGainMode)
        let incomingTargetVol = max(0, min(1, requestedVolume * nextRG))
        let outgoingStartVol = outgoingMixer.outputVolume

        currentTrackGeneration &+= 1
        let gen = currentTrackGeneration
        incomingNode.stop()
        ensureEngineRunning()

        let sr = nextFile.processingFormat.sampleRate
        incomingNode.scheduleSegment(
            nextFile,
            startingFrame: 0,
            frameCount: AVAudioFrameCount(nextFile.length),
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, self.currentTrackGeneration == gen, !self.isCrossfading else { return }
                self.isPlaying = false
                self.delegate?.audioEngineDidFinishCurrentTrack()
            }
        }

        incomingMixer.outputVolume = 0
        incomingNode.play()

        usingNodeA.toggle()
        activeAudioFile = nextFile
        seekFrameOffset = 0
        durationSeconds = sr > 0 ? Double(nextFile.length) / sr : nextSong.durationSeconds
        currentReplayGain = nextRG

        let totalSteps = max(1, durationSec * 20)
        var step = 0
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            step += 1
            let progress = min(1.0, Float(step) / Float(totalSteps))
            incomingMixer.outputVolume = progress * incomingTargetVol
            outgoingMixer.outputVolume = (1.0 - progress) * outgoingStartVol
            if step >= totalSteps {
                timer.cancel()
                outgoingNode.stop()
                self.isCrossfading = false
            }
        }
        crossfadeTimer = timer
        timer.resume()

        delegate?.audioEngineDidTransitionCrossfade()
        return true
    }

    // MARK: - Live Audio Parameters

    func applySpeedPitch(speed: Float, pitch: Float) {
        let clampedSpeed = max(0.25, min(4.0, speed))
        let clampedPitch = max(0.5, min(2.0, pitch))
        timePitch.rate = clampedSpeed
        // Convert pitch multiplier (0.5..2.0) to cents (-1200..+1200)
        timePitch.pitch = 1200.0 * log2(clampedPitch)
        if isUsingAVPlayer && isPlaying {
            avPlayer?.rate = clampedSpeed
        }
    }

    func applyEqualizer(enabled: Bool, bandsDb: [Float]) {
        eqNode.bypass = !enabled
        for i in 0..<min(10, bandsDb.count) {
            eqNode.bands[i].gain = max(-12.0, min(12.0, bandsDb[i]))
        }
    }

    func updateReplayGain(for song: Song?, mode: ReplayGainMode) {
        if let song = song {
            currentReplayGain = ReplayGainUtil.shared.multiplier(for: song, mode: mode)
        } else {
            currentReplayGain = 1.0
        }
        applyCurrentVolume()
    }

    private var effectiveVolume: Float {
        max(0, min(1, requestedVolume * currentReplayGain))
    }

    private func applyCurrentVolume() {
        let vol = effectiveVolume
        if isUsingAVPlayer {
            avPlayer?.volume = vol
        } else if !isCrossfading {
            activeMixer.outputVolume = vol
        }
    }

    private func fadeVolume(
        mixer: AVAudioMixerNode,
        from: Float,
        to: Float,
        durationMs: Int,
        completion: (() -> Void)? = nil
    ) {
        fadeTimer?.cancel()
        let steps = max(1, durationMs / 25)
        var currentStep = 0
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(25))
        timer.setEventHandler {
            currentStep += 1
            let t = min(1.0, Float(currentStep) / Float(steps))
            mixer.outputVolume = from + (to - from) * t
            if currentStep >= steps {
                timer.cancel()
                completion?()
            }
        }
        fadeTimer = timer
        timer.resume()
    }

    private func cancelTimers() {
        fadeTimer?.cancel()
        fadeTimer = nil
        crossfadeTimer?.cancel()
        crossfadeTimer = nil
    }

    private func stopAVPlayer() {
        if let obs = avPlayerEndObserver {
            NotificationCenter.default.removeObserver(obs)
            avPlayerEndObserver = nil
        }
        avPlayer?.pause()
        avPlayer = nil
    }

    // MARK: - Interruption & Route Change (Headphones Unplug)

    private func observeSystemNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMediaServicesReset(_:)),
            name: AVAudioSession.mediaServicesWereResetNotification,
            object: nil
        )
    }

    @objc private func handleMediaServicesReset(_ notification: Notification) {
        DispatchQueue.main.async {
            self.activateAudioSession()
            self.ensureEngineRunning()
        }
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

        DispatchQueue.main.async {
            switch type {
            case .began:
                if self.isPlaying {
                    self.pausedByInterruption = true
                    self.pause(force: true)
                    self.delegate?.audioEngineDidPauseExternally()
                }
            case .ended:
                let optRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: optRaw)
                if self.pausedByInterruption && options.contains(.shouldResume) {
                    self.pausedByInterruption = false
                    self.play()
                }
            @unknown default:
                break
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard let info = notification.userInfo,
              let reasonRaw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }

        if reason == .oldDeviceUnavailable {
            DispatchQueue.main.async {
                if self.isPlaying {
                    self.pause(force: true)
                    self.delegate?.audioEngineDidPauseExternally()
                }
            }
        }
    }
}
