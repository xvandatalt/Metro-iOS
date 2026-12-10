import Foundation
import AVFoundation

protocol MetroAudioEngineDelegate: AnyObject {
    func audioEngineDidFinishCurrentTrack()
    func audioEngineDidTransitionCrossfade()
    func audioEngineDidPauseExternally()
}

/// Unified iOS 15 Audio Engine modeled after Musicolet-iOS's proven `PCMStreamDecoder` + `AVAudioEngine` pipeline:
/// - Streams BOTH Sandbox `Documents/` files (`AVAudioFileStreamDecoder`) AND local synced iTunes tracks
///   (`ipod-library://` via `AVAssetReaderStreamDecoder`) as canonical stereo Float32 PCM buffers into a single
///   `AVAudioEngine` graph:
///   `playerNodeA/B -> mixerA/B -> AVAudioUnitTimePitch (Speed & Pitch) -> AVAudioUnitEQ (10-band) -> mainMixerNode`.
/// - Guarantees Pitch, Speed, 10-band EQ, ReplayGain, Audio Fade, and Crossfade work identically on BOTH iTunes & Documents tracks!
final class MetroAudioEngine {
    static let eqFrequencies: [Float] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

    weak var delegate: MetroAudioEngineDelegate?

    private let engine = AVAudioEngine()
    private let playerNodeA = AVAudioPlayerNode()
    private let playerNodeB = AVAudioPlayerNode()
    private let mixerA = AVAudioMixerNode()
    private let mixerB = AVAudioMixerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 10)

    private let streamQueue = DispatchQueue(label: "io.github.xvandatalt.metro.audiostream", qos: .userInitiated)
    private var currentGraphFormat: AVAudioFormat?

    private var usingNodeA = true
    private var activeDecoder: PCMStreamDecoder?
    private var crossfadeOutgoingDecoder: PCMStreamDecoder?
    private var streamGeneration: UInt64 = 0
    private var scheduledBuffersCount: Int = 0
    private let maxScheduledBuffers: Int = 4
    private let chunkFrames: AVAudioFrameCount = 8192

    private var baseSeekOffsetMs: Int64 = 0
    private var currentDurationMs: Int64 = 0

    // Last-resort AVPlayer fallback (only if AVAssetReader ever refuses an exotic track)
    private var avPlayer: AVPlayer?
    private var avPlayerEndObserver: NSObjectProtocol?
    private var isUsingAVPlayer = false

    private var fadeTimer: DispatchSourceTimer?
    private var crossfadeTimer: DispatchSourceTimer?
    private var isCrossfading = false
    private var currentReplayGain: Float = 1.0
    private var requestedVolume: Float = 1.0
    private var pausedByInterruption = false

    private var currentSpeed: Float = 1.0
    private var currentPitchMultiplier: Float = 1.0
    private var eqEnabled: Bool = false
    private var eqBandsDb: [Float] = Array(repeating: 0, count: 10)

    private(set) var isPlaying = false
    private(set) var durationSeconds: TimeInterval = 0

    private var activeNode: AVAudioPlayerNode { usingNodeA ? playerNodeA : playerNodeB }
    private var inactiveNode: AVAudioPlayerNode { usingNodeA ? playerNodeB : playerNodeA }
    private var activeMixer: AVAudioMixerNode { usingNodeA ? mixerA : mixerB }
    private var inactiveMixer: AVAudioMixerNode { usingNodeA ? mixerB : mixerA }

    init() {
        activateAudioSession()
        configureNodesInitial()
        observeSystemNotifications()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        stop()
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
                // Ignored on headless simulator without audio hardware
            }
        }
    }

    private func configureNodesInitial() {
        engine.attach(playerNodeA)
        engine.attach(playerNodeB)
        engine.attach(mixerA)
        engine.attach(mixerB)
        engine.attach(timePitch)
        engine.attach(eqNode)

        timePitch.bypass = false
        timePitch.overlap = 8.0

        for (i, freq) in Self.eqFrequencies.enumerated() {
            let band = eqNode.bands[i]
            band.filterType = .parametric
            band.frequency = freq
            band.bandwidth = 1.0
            band.gain = 0.0
            band.bypass = false
        }
        eqNode.bypass = true

        if let defaultFmt = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) {
            connectGraph(format: defaultFmt)
        }
    }

    /// Reconnects the AVAudioEngine graph to match the exact canonical stereo sample rate of the decoded stream
    /// (matching MusicoletAudioEngine's `connectGraph(format:)` so `AVAudioUnitTimePitch` always runs cleanly).
    private func connectGraph(format: AVAudioFormat) {
        if let cur = currentGraphFormat,
           cur.sampleRate == format.sampleRate,
           cur.channelCount == format.channelCount {
            return
        }

        let wasRunning = engine.isRunning
        if wasRunning {
            playerNodeA.stop()
            playerNodeB.stop()
            engine.stop()
        }

        engine.disconnectNodeOutput(playerNodeA)
        engine.disconnectNodeOutput(playerNodeB)
        engine.disconnectNodeOutput(mixerA)
        engine.disconnectNodeOutput(mixerB)
        engine.disconnectNodeOutput(timePitch)
        engine.disconnectNodeOutput(eqNode)

        engine.connect(playerNodeA, to: mixerA, format: format)
        engine.connect(playerNodeB, to: mixerB, format: format)
        engine.connect(mixerA, to: timePitch, format: format)
        engine.connect(mixerB, to: timePitch, format: format)
        engine.connect(timePitch, to: eqNode, format: format)
        engine.connect(eqNode, to: engine.mainMixerNode, format: format)

        currentGraphFormat = format
        engine.prepare()
        if wasRunning {
            try? engine.start()
        }
    }

    private func ensureEngineRunning() {
        if !engine.isRunning {
            activateAudioSession()
            engine.prepare()
            try? engine.start()
        }
    }

    // MARK: - Playback API

    func loadAndPlay(song: Song, startPositionSec: TimeInterval = 0, autoPlay: Bool = true) {
        cancelTimers()
        activateAudioSession()

        let prefs = PreferencesStore.shared
        currentReplayGain = ReplayGainUtil.shared.multiplier(for: song, mode: prefs.replayGainMode)
        currentSpeed = max(0.25, min(4.0, prefs.playbackSpeed))
        currentPitchMultiplier = max(0.5, min(2.0, prefs.playbackPitch))
        eqEnabled = prefs.equalizerEnabled
        eqBandsDb = prefs.equalizerBandsDb

        // Open unified PCM stream decoder for BOTH Sandbox files AND iTunes `ipod-library://` tracks!
        if let decoder = try? MetroAudioDecoderFactory.openDecoder(for: song) {
            stopAVPlayer()
            isUsingAVPlayer = false

            let fmt = decoder.outputFormat
            let durMs = decoder.durationMs > 0 ? decoder.durationMs : song.durationMs
            let startMs = max(0, min(Int64(startPositionSec * 1000.0), max(0, durMs - 200)))

            activeNode.stop()
            inactiveNode.stop()

            let gen: UInt64 = streamQueue.sync {
                self.streamGeneration &+= 1
                self.activeDecoder?.close()
                self.crossfadeOutgoingDecoder?.close()
                self.crossfadeOutgoingDecoder = nil
                self.activeDecoder = decoder
                self.currentDurationMs = durMs
                self.baseSeekOffsetMs = startMs
                self.scheduledBuffersCount = 0
                if startMs > 0 {
                    decoder.seek(toMs: startMs)
                }
                return self.streamGeneration
            }

            durationSeconds = Double(durMs) / 1000.0
            connectGraph(format: fmt)
            applyDSPToNodes()
            ensureEngineRunning()

            let targetNode = activeNode
            streamQueue.async { [weak self] in
                self?.fillBufferQueue(generation: gen, node: targetNode)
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
            return
        }

        // Last-resort AVPlayer fallback (only if decoder cannot open an exotic container)
        guard let url = song.fileURL else { return }
        stopPCMInternal()
        isUsingAVPlayer = true
        durationSeconds = song.durationSeconds

        let gen: UInt64 = streamQueue.sync {
            self.streamGeneration &+= 1
            return self.streamGeneration
        }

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
            guard let self = self else { return }
            let curGen = self.streamQueue.sync { self.streamGeneration }
            guard curGen == gen else { return }
            self.isPlaying = false
            self.delegate?.audioEngineDidFinishCurrentTrack()
        }

        if startPositionSec > 0 {
            player.seek(to: CMTime(seconds: startPositionSec, preferredTimescale: 1000))
        }
        if autoPlay {
            player.play()
            player.rate = currentSpeed
            isPlaying = true
        } else {
            isPlaying = false
        }
    }

    func play() {
        activateAudioSession()
        let prefs = PreferencesStore.shared
        if isUsingAVPlayer {
            avPlayer?.volume = effectiveVolume
            avPlayer?.play()
            avPlayer?.rate = currentSpeed
            isPlaying = true
            return
        }
        ensureEngineRunning()
        applyDSPToNodes()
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
        stopPCMInternal()
        stopAVPlayer()
        isPlaying = false
        isCrossfading = false
    }

    private func stopPCMInternal() {
        streamQueue.sync {
            self.streamGeneration &+= 1
            self.scheduledBuffersCount = 0
            self.activeDecoder?.close()
            self.activeDecoder = nil
            self.crossfadeOutgoingDecoder?.close()
            self.crossfadeOutgoingDecoder = nil
        }
        playerNodeA.stop()
        playerNodeB.stop()
    }

    func seek(to seconds: TimeInterval) {
        let clampedSec = max(0, min(durationSeconds, seconds))
        if isUsingAVPlayer {
            avPlayer?.seek(to: CMTime(seconds: clampedSec, preferredTimescale: 1000), toleranceBefore: .zero, toleranceAfter: .zero)
            return
        }
        let targetMs = Int64(clampedSec * 1000.0)
        let wasPlaying = isPlaying

        let gen: UInt64 = streamQueue.sync {
            self.streamGeneration &+= 1
            self.scheduledBuffersCount = 0
            self.baseSeekOffsetMs = targetMs
            self.activeDecoder?.seek(toMs: targetMs)
            return self.streamGeneration
        }

        activeNode.stop()
        let targetNode = activeNode
        streamQueue.async { [weak self] in
            self?.fillBufferQueue(generation: gen, node: targetNode)
            if wasPlaying {
                DispatchQueue.main.async {
                    guard let self = self, self.isPlaying else { return }
                    self.ensureEngineRunning()
                    targetNode.play()
                }
            }
        }
    }

    var currentTimeSeconds: TimeInterval {
        if isUsingAVPlayer {
            guard let t = avPlayer?.currentTime().seconds, t.isFinite else { return 0 }
            return max(0, t)
        }
        guard let nodeTime = activeNode.lastRenderTime,
              let playerTime = activeNode.playerTime(forNodeTime: nodeTime),
              playerTime.sampleRate > 0 else {
            return Double(baseSeekOffsetMs) / 1000.0
        }
        let playedMs = Int64((Double(playerTime.sampleTime) / playerTime.sampleRate) * 1000.0)
        let totalMs = max(0, min(currentDurationMs > 0 ? currentDurationMs : Int64.max, baseSeekOffsetMs + playedMs))
        return Double(totalMs) / 1000.0
    }

    /// Initiates smooth crossfade to the next song (works for BOTH iTunes & Sandbox tracks sharing sample rate!).
    func startCrossfade(to nextSong: Song, durationSec: Int) -> Bool {
        guard durationSec > 0, !isCrossfading, !isUsingAVPlayer,
              let nextDecoder = try? MetroAudioDecoderFactory.openDecoder(for: nextSong),
              let curFmt = currentGraphFormat,
              nextDecoder.outputFormat.sampleRate == curFmt.sampleRate else {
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

        let durMs = nextDecoder.durationMs > 0 ? nextDecoder.durationMs : nextSong.durationMs
        incomingNode.stop()

        let gen: UInt64 = streamQueue.sync {
            self.streamGeneration &+= 1
            self.crossfadeOutgoingDecoder?.close()
            self.crossfadeOutgoingDecoder = self.activeDecoder
            self.activeDecoder = nextDecoder
            self.currentDurationMs = durMs
            self.baseSeekOffsetMs = 0
            self.scheduledBuffersCount = 0
            return self.streamGeneration
        }

        ensureEngineRunning()
        usingNodeA.toggle()
        durationSeconds = Double(durMs) / 1000.0
        currentReplayGain = nextRG

        streamQueue.async { [weak self] in
            self?.fillBufferQueue(generation: gen, node: incomingNode)
        }

        incomingMixer.outputVolume = 0
        incomingNode.play()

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
                self.streamQueue.async {
                    self.crossfadeOutgoingDecoder?.close()
                    self.crossfadeOutgoingDecoder = nil
                }
                self.isCrossfading = false
            }
        }
        crossfadeTimer = timer
        timer.resume()

        delegate?.audioEngineDidTransitionCrossfade()
        return true
    }

    // MARK: - Live Audio Parameters (Speed, Pitch, 10-band EQ, ReplayGain)

    func applySpeedPitch(speed: Float, pitch: Float) {
        currentSpeed = max(0.25, min(4.0, speed))
        currentPitchMultiplier = max(0.5, min(2.0, pitch))
        applyDSPToNodes()
        if isUsingAVPlayer && isPlaying {
            avPlayer?.rate = currentSpeed
        }
    }

    func applyEqualizer(enabled: Bool, bandsDb: [Float]) {
        eqEnabled = enabled
        eqBandsDb = bandsDb
        applyDSPToNodes()
    }

    func updateReplayGain(for song: Song?, mode: ReplayGainMode) {
        if let song = song {
            currentReplayGain = ReplayGainUtil.shared.multiplier(for: song, mode: mode)
        } else {
            currentReplayGain = 1.0
        }
        applyCurrentVolume()
    }

    private func applyDSPToNodes() {
        timePitch.bypass = false
        timePitch.rate = currentSpeed
        // Convert pitch multiplier (0.50x..2.00x) to cents (-1200..+1200 cents = -12..+12 semitones)
        let cents = max(-2400.0, min(2400.0, 1200.0 * log2(currentPitchMultiplier)))
        timePitch.pitch = cents

        eqNode.bypass = !eqEnabled
        for i in 0..<min(10, eqBandsDb.count) {
            eqNode.bands[i].gain = max(-12.0, min(12.0, eqBandsDb[i]))
            eqNode.bands[i].bypass = !eqEnabled
        }
    }

    // MARK: - Buffer Streaming Pump (Musicolet-iOS Pattern)

    private func fillBufferQueue(generation: UInt64, node: AVAudioPlayerNode) {
        guard generation == streamGeneration, let decoder = activeDecoder else { return }

        while scheduledBuffersCount < maxScheduledBuffers && !decoder.isAtEnd {
            guard let buffer = decoder.readNextBuffer(frameCapacity: chunkFrames) else {
                break
            }
            scheduledBuffersCount += 1

            node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                guard let self = self else { return }
                self.streamQueue.async {
                    guard generation == self.streamGeneration else { return }
                    self.scheduledBuffersCount = max(0, self.scheduledBuffersCount - 1)
                    if let dec = self.activeDecoder, !dec.isAtEnd {
                        self.fillBufferQueue(generation: generation, node: node)
                    } else if self.scheduledBuffersCount == 0 {
                        DispatchQueue.main.async {
                            if self.isPlaying && !self.isCrossfading {
                                self.isPlaying = false
                                self.delegate?.audioEngineDidFinishCurrentTrack()
                            }
                        }
                    }
                }
            }
        }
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

    // MARK: - System Notifications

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
            self.currentGraphFormat = nil
            if let fmt = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) {
                self.connectGraph(format: fmt)
            }
            self.applyDSPToNodes()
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
