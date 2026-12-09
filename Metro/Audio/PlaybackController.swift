import Foundation
import MediaPlayer
import UIKit
import Combine

/// Pure shuffle helper matching Metro Android `ShuffleHelper.makeShuffleList(list, current)`:
/// Removes current song, shuffles the rest, inserts current at index 0.
enum ShuffleHelper {
    static func makeShuffleList<T>(_ list: [T], currentIndex: Int) -> [T] {
        guard !list.isEmpty else { return [] }
        guard currentIndex >= 0 && currentIndex < list.count else {
            return list.shuffled()
        }
        var copy = list
        let current = copy.remove(at: currentIndex)
        copy.shuffle()
        copy.insert(current, at: 0)
        return copy
    }
}

@MainActor
final class PlaybackController: ObservableObject, MetroAudioEngineDelegate {
    static let shared = PlaybackController()

    @Published private(set) var playingQueue: [Song] = []
    @Published private(set) var originalPlayingQueue: [Song] = []
    @Published private(set) var currentIndex: Int = -1
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var currentTimeMs: Int64 = 0
    @Published private(set) var durationMs: Int64 = 0
    @Published var shuffleMode: ShuffleMode = .off
    @Published var repeatMode: RepeatMode = .none

    @Published private(set) var currentArtwork: UIImage?
    @Published private(set) var currentPalette: ArtworkPalette = .fallback
    @Published private(set) var currentLyrics: LyricsBundle = LyricsBundle(synchronized: nil, plainText: nil, sidecarURL: nil)

    // Sleep Timer state
    @Published private(set) var sleepTimerEndDate: Date?
    @Published private(set) var sleepTimerRemainingSeconds: Int = 0
    @Published private(set) var pendingQuitAfterCurrentSong: Bool = false

    private let engine = MetroAudioEngine()
    private let prefs = PreferencesStore.shared
    private let db = MetroDatabase.shared
    private let positionStore = PlaybackPositionStore.shared
    private var progressTimer: Timer?
    private var sleepTimer: Timer?
    private var hasBumpedPlayCountForCurrentTrack = false
    private var hasTriggeredCrossfadeForCurrentTrack = false

    var currentSong: Song? {
        guard currentIndex >= 0 && currentIndex < playingQueue.count else { return nil }
        return playingQueue[currentIndex]
    }

    var nextSong: Song? {
        guard let nextIdx = computeNextIndex(force: false), nextIdx < playingQueue.count else { return nil }
        return playingQueue[nextIdx]
    }

    var progressFraction: Double {
        guard durationMs > 0 else { return 0 }
        return max(0, min(1, Double(currentTimeMs) / Double(durationMs)))
    }

    var remainingQueueDurationMs: Int64 {
        guard currentIndex >= 0, currentIndex + 1 < playingQueue.count else { return 0 }
        return playingQueue[(currentIndex + 1)...].reduce(0) { $0 + $1.durationMs }
    }

    private init() {
        engine.delegate = self
        UIApplication.shared.beginReceivingRemoteControlEvents()
        setupRemoteCommandCenter()
        startProgressTimer()
        restoreModes()
    }

    private func restoreModes() {
        let d = UserDefaults.standard
        shuffleMode = ShuffleMode(rawValue: d.integer(forKey: "SAVED_SHUFFLE_MODE")) ?? .off
        repeatMode = RepeatMode(rawValue: d.integer(forKey: "SAVED_REPEAT_MODE")) ?? .none
    }

    func restoreSavedQueueIfNeeded(using library: LibraryStore) {
        guard playingQueue.isEmpty else { return }
        let saved = db.loadQueues()
        let map = library.songsById
        let restoredPlaying = saved.playing.compactMap { map[$0] }
        let restoredOriginal = saved.original.compactMap { map[$0] }
        guard !restoredPlaying.isEmpty else { return }

        playingQueue = restoredPlaying
        originalPlayingQueue = restoredOriginal.count == restoredPlaying.count ? restoredOriginal : restoredPlaying
        let savedPos = UserDefaults.standard.integer(forKey: "SAVED_POSITION")
        currentIndex = max(0, min(playingQueue.count - 1, savedPos))
        let savedTrackMs = Int64(UserDefaults.standard.integer(forKey: "SAVED_POSITION_IN_TRACK"))
        if let song = currentSong {
            durationMs = song.durationMs
            currentTimeMs = min(savedTrackMs, song.durationMs)
            loadTrackMetadata(song)
            engine.loadAndPlay(song: song, startPositionSec: Double(currentTimeMs) / 1000.0, autoPlay: false)
            updateNowPlayingInfo()
        }
    }

    // MARK: - Queue Operations

    func openQueue(_ songs: [Song], startIndex: Int = 0, autoPlay: Bool = true) {
        guard !songs.isEmpty else { return }
        saveCurrentResumePosition()
        let clamped = max(0, min(songs.count - 1, startIndex))
        originalPlayingQueue = songs
        if shuffleMode == .on {
            playingQueue = ShuffleHelper.makeShuffleList(songs, currentIndex: clamped)
            currentIndex = 0
        } else {
            playingQueue = songs
            currentIndex = clamped
        }
        persistQueues()
        openCurrentTrack(autoPlay: autoPlay)
    }

    func openAndShuffleQueue(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        shuffleMode = .on
        UserDefaults.standard.set(shuffleMode.rawValue, forKey: "SAVED_SHUFFLE_MODE")
        originalPlayingQueue = songs
        playingQueue = songs.shuffled()
        currentIndex = 0
        persistQueues()
        openCurrentTrack(autoPlay: true)
    }

    func playNext(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        if playingQueue.isEmpty {
            openQueue(songs, startIndex: 0, autoPlay: true)
            return
        }
        let insertIdx = min(playingQueue.count, currentIndex + 1)
        playingQueue.insert(contentsOf: songs, at: insertIdx)
        originalPlayingQueue.append(contentsOf: songs)
        persistQueues()
    }

    func enqueue(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        if playingQueue.isEmpty {
            openQueue(songs, startIndex: 0, autoPlay: true)
            return
        }
        playingQueue.append(contentsOf: songs)
        originalPlayingQueue.append(contentsOf: songs)
        persistQueues()
    }

    func playSong(at index: Int) {
        guard index >= 0 && index < playingQueue.count else { return }
        saveCurrentResumePosition()
        currentIndex = index
        openCurrentTrack(autoPlay: true)
    }

    func moveSong(from source: IndexSet, to destination: Int) {
        let currentId = currentSong?.id
        playingQueue.move(fromOffsets: source, toOffset: destination)
        if let cid = currentId, let newIdx = playingQueue.firstIndex(where: { $0.id == cid }) {
            currentIndex = newIdx
        }
        persistQueues()
    }

    func removeSong(at index: Int) {
        guard index >= 0 && index < playingQueue.count else { return }
        let removed = playingQueue.remove(at: index)
        if let origIdx = originalPlayingQueue.firstIndex(where: { $0.id == removed.id }) {
            originalPlayingQueue.remove(at: origIdx)
        }
        if playingQueue.isEmpty {
            clearQueue()
            return
        }
        if index < currentIndex {
            currentIndex -= 1
        } else if index == currentIndex {
            currentIndex = min(currentIndex, playingQueue.count - 1)
            openCurrentTrack(autoPlay: isPlaying)
        }
        persistQueues()
    }

    func clearQueue() {
        saveCurrentResumePosition()
        engine.stop()
        playingQueue = []
        originalPlayingQueue = []
        currentIndex = -1
        isPlaying = false
        currentTimeMs = 0
        durationMs = 0
        currentArtwork = nil
        currentPalette = .fallback
        currentLyrics = LyricsBundle(synchronized: nil, plainText: nil, sidecarURL: nil)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        persistQueues()
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard currentSong != nil else { return }
        engine.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func pause(force: Bool = false) {
        saveCurrentResumePosition()
        engine.pause(force: force)
        isPlaying = false
        UserDefaults.standard.set(Int(currentTimeMs), forKey: "SAVED_POSITION_IN_TRACK")
        updateNowPlayingInfo()
    }

    func playNextTrack(force: Bool = true) {
        saveCurrentResumePosition()
        guard let nextIdx = computeNextIndex(force: force) else {
            pause(force: true)
            seek(toMs: 0)
            return
        }
        currentIndex = nextIdx
        openCurrentTrack(autoPlay: true)
    }

    /// Exact Metro Android `back(force)`: if progress > 2000ms seeks to 0, else previous track.
    func playPreviousTrack(force: Bool = false) {
        if !force && currentTimeMs > 2000 {
            seek(toMs: 0)
            return
        }
        saveCurrentResumePosition()
        guard !playingQueue.isEmpty else { return }
        if currentIndex > 0 {
            currentIndex -= 1
        } else if repeatMode == .all {
            currentIndex = playingQueue.count - 1
        } else {
            seek(toMs: 0)
            return
        }
        openCurrentTrack(autoPlay: true)
    }

    func seek(toMs ms: Int64) {
        let clamped = max(0, min(durationMs, ms))
        currentTimeMs = clamped
        engine.seek(to: Double(clamped) / 1000.0)
        UserDefaults.standard.set(Int(clamped), forKey: "SAVED_POSITION_IN_TRACK")
        updateNowPlayingInfo()
    }

    func toggleShuffle() {
        guard !playingQueue.isEmpty else {
            shuffleMode = (shuffleMode == .off) ? .on : .off
            UserDefaults.standard.set(shuffleMode.rawValue, forKey: "SAVED_SHUFFLE_MODE")
            return
        }
        let current = currentSong
        if shuffleMode == .off {
            shuffleMode = .on
            playingQueue = ShuffleHelper.makeShuffleList(originalPlayingQueue, currentIndex: originalPlayingQueue.firstIndex(where: { $0.id == current?.id }) ?? 0)
            currentIndex = 0
        } else {
            shuffleMode = .off
            playingQueue = originalPlayingQueue
            if let cid = current?.id, let idx = playingQueue.firstIndex(where: { $0.id == cid }) {
                currentIndex = idx
            }
        }
        UserDefaults.standard.set(shuffleMode.rawValue, forKey: "SAVED_SHUFFLE_MODE")
        persistQueues()
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
        UserDefaults.standard.set(repeatMode.rawValue, forKey: "SAVED_REPEAT_MODE")
    }

    // MARK: - Live Audio Settings Updates

    func applyAudioSettings() {
        engine.applySpeedPitch(speed: prefs.playbackSpeed, pitch: prefs.playbackPitch)
        engine.applyEqualizer(enabled: prefs.equalizerEnabled, bandsDb: prefs.equalizerBandsDb)
        engine.updateReplayGain(for: currentSong, mode: prefs.replayGainMode)
        updateNowPlayingInfo()
    }

    func reloadCurrentLyrics() {
        guard let song = currentSong else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let bundle = LyricsManager.loadLyrics(for: song)
            DispatchQueue.main.async {
                if self.currentSong?.id == song.id {
                    self.currentLyrics = bundle
                }
            }
        }
    }

    // MARK: - Sleep Timer

    func startSleepTimer(minutes: Int, finishLastSong: Bool) {
        cancelSleepTimer()
        let clamped = max(1, min(100, minutes))
        prefs.lastSleepTimerMinutes = clamped
        prefs.sleepTimerFinishLastSong = finishLastSong
        let end = Date().addingTimeInterval(TimeInterval(clamped * 60))
        sleepTimerEndDate = end
        sleepTimerRemainingSeconds = clamped * 60
        pendingQuitAfterCurrentSong = false

        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickSleepTimer()
            }
        }
    }

    func cancelSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerEndDate = nil
        sleepTimerRemainingSeconds = 0
        pendingQuitAfterCurrentSong = false
    }

    private func tickSleepTimer() {
        guard let end = sleepTimerEndDate else { return }
        let rem = Int(ceil(end.timeIntervalSinceNow))
        if rem <= 0 {
            sleepTimer?.invalidate()
            sleepTimer = nil
            sleepTimerEndDate = nil
            sleepTimerRemainingSeconds = 0
            if prefs.sleepTimerFinishLastSong {
                pendingQuitAfterCurrentSong = true
            } else {
                pause(force: false)
            }
        } else {
            sleepTimerRemainingSeconds = rem
        }
    }

    // MARK: - MetroAudioEngineDelegate

    nonisolated func audioEngineDidFinishCurrentTrack() {
        Task { @MainActor in
            var bgTaskId: UIBackgroundTaskIdentifier = .invalid
            bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "MetroTrackTransition") {
                if bgTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                    bgTaskId = .invalid
                }
            }
            if let song = currentSong {
                positionStore.clearResumePosition(songPath: song.dataPath)
            }
            if pendingQuitAfterCurrentSong {
                pendingQuitAfterCurrentSong = false
                isPlaying = false
                updateNowPlayingInfo()
            } else {
                playNextTrack(force: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if bgTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                    bgTaskId = .invalid
                }
            }
        }
    }

    nonisolated func audioEngineDidTransitionCrossfade() {
        Task { @MainActor in
            if let song = currentSong {
                positionStore.clearResumePosition(songPath: song.dataPath)
            }
            if let nextIdx = computeNextIndex(force: false) {
                currentIndex = nextIdx
                if let song = currentSong {
                    durationMs = song.durationMs
                    currentTimeMs = 0
                    hasBumpedPlayCountForCurrentTrack = false
                    hasTriggeredCrossfadeForCurrentTrack = false
                    recordTrackStart(song)
                    loadTrackMetadata(song)
                    updateNowPlayingInfo()
                }
            }
        }
    }

    nonisolated func audioEngineDidPauseExternally() {
        Task { @MainActor in
            isPlaying = false
            saveCurrentResumePosition()
            updateNowPlayingInfo()
        }
    }

    // MARK: - Internal Helpers

    private func openCurrentTrack(autoPlay: Bool) {
        guard let song = currentSong else { return }
        hasBumpedPlayCountForCurrentTrack = false
        hasTriggeredCrossfadeForCurrentTrack = false
        durationMs = song.durationMs

        var startMs: Int64 = 0
        if prefs.resumeLongTracks, let saved = positionStore.resumePosition(for: song.dataPath, durationMs: song.durationMs) {
            startMs = saved
        }
        currentTimeMs = startMs

        engine.loadAndPlay(song: song, startPositionSec: Double(startMs) / 1000.0, autoPlay: autoPlay)
        isPlaying = autoPlay

        UserDefaults.standard.set(currentIndex, forKey: "SAVED_POSITION")
        recordTrackStart(song)
        loadTrackMetadata(song)
        updateNowPlayingInfo()
    }

    private func recordTrackStart(_ song: Song) {
        if !prefs.pauseHistory {
            db.recordHistory(songId: song.id)
        }
    }

    private func loadTrackMetadata(_ song: Song) {
        DispatchQueue.global(qos: .userInitiated).async {
            let art = ArtworkPaletteExtractor.shared.artwork(for: song, targetSize: CGSize(width: 600, height: 600))
            let palette = ArtworkPaletteExtractor.shared.extractPalette(from: art, cacheKey: song.id)
            let lyrics = LyricsManager.loadLyrics(for: song)
            DispatchQueue.main.async {
                guard self.currentSong?.id == song.id else { return }
                self.currentArtwork = art
                self.currentPalette = palette
                self.currentLyrics = lyrics
                self.updateNowPlayingInfo()
            }
        }
    }

    private func computeNextIndex(force: Bool) -> Int? {
        guard !playingQueue.isEmpty else { return nil }
        if repeatMode == .one && !force {
            return currentIndex
        }
        if currentIndex + 1 < playingQueue.count {
            return currentIndex + 1
        }
        if repeatMode == .all {
            return 0
        }
        return nil
    }

    private func saveCurrentResumePosition() {
        guard prefs.resumeLongTracks, let song = currentSong else { return }
        positionStore.saveResumePosition(songPath: song.dataPath, durationMs: song.durationMs, positionMs: currentTimeMs)
    }

    private func persistQueues() {
        db.saveQueues(playing: playingQueue.map(\.id), original: originalPlayingQueue.map(\.id))
        UserDefaults.standard.set(currentIndex, forKey: "SAVED_POSITION")
    }

    private func startProgressTimer() {
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickProgress()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        progressTimer = timer
    }

    private func tickProgress() {
        guard isPlaying, let song = currentSong else { return }
        let posMs = Int64(engine.currentTimeSeconds * 1000.0)
        currentTimeMs = min(durationMs, max(0, posMs))

        // Bump play count once listened > 50% (matching Android SongPlayCountHelper)
        if !hasBumpedPlayCountForCurrentTrack && durationMs > 0 && currentTimeMs > durationMs / 2 {
            hasBumpedPlayCountForCurrentTrack = true
            db.bumpPlayCount(songId: song.id)
        }

        // Crossfade trigger check
        let cfSec = prefs.crossFadeDurationSec
        if cfSec > 0 && !hasTriggeredCrossfadeForCurrentTrack && !pendingQuitAfterCurrentSong {
            let remainingSec = Int((durationMs - currentTimeMs) / 1000)
            if remainingSec > 0 && remainingSec <= cfSec, let upcoming = nextSong, upcoming.id != song.id {
                hasTriggeredCrossfadeForCurrentTrack = true
                _ = engine.startCrossfade(to: upcoming, durationSec: cfSec)
            }
        }
    }

    // MARK: - Lock Screen & Control Center (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`)

    private func setupRemoteCommandCenter() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playNextTrack(force: true) }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playPreviousTrack(force: false) }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(toMs: Int64(posEvent.positionTime * 1000.0)) }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artistName,
            MPMediaItemPropertyAlbumTitle: song.albumName,
            MPMediaItemPropertyPlaybackDuration: Double(durationMs) / 1000.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(currentTimeMs) / 1000.0,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(prefs.playbackSpeed) : 0.0
        ]
        if let art = currentArtwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: art.size) { _ in art }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
