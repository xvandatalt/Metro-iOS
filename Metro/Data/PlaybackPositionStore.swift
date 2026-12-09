import Foundation

/// Exact port of Metro Android's `PlaybackPositionStore.kt`:
/// - Per-track resume positions for long tracks >= 10 min (600,000 ms), clearing within 30s of start/end, LRU cap 200.
/// - Per-track bookmarks rejecting duplicates within 1000ms.
final class PlaybackPositionStore: ObservableObject {
    static let shared = PlaybackPositionStore()

    static let minResumeDurationMs: Int64 = 10 * 60 * 1000 // 10 minutes
    static let edgeThresholdMs: Int64 = 30 * 1000          // 30 seconds
    static let maxResumeEntries: Int = 200
    static let bookmarkDedupThresholdMs: Int64 = 1000

    private let defaults: UserDefaults
    private let resumeKey = "resume_positions_ordered"
    private let bookmarksKey = "playback_bookmarks"

    private struct ResumeEntry: Codable {
        let songPath: String
        let positionMs: Int64
    }

    @Published private(set) var bookmarks: [PlaybackBookmark] = []
    private var resumeEntries: [ResumeEntry] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: - Resume Long Tracks

    func saveResumePosition(songPath: String, durationMs: Int64, positionMs: Int64) {
        guard !songPath.isEmpty else { return }
        guard durationMs >= Self.minResumeDurationMs else {
            clearResumePosition(songPath: songPath)
            return
        }
        if positionMs < Self.edgeThresholdMs || (durationMs - positionMs) < Self.edgeThresholdMs {
            clearResumePosition(songPath: songPath)
            return
        }
        resumeEntries.removeAll { $0.songPath == songPath }
        resumeEntries.append(ResumeEntry(songPath: songPath, positionMs: positionMs))
        if resumeEntries.count > Self.maxResumeEntries {
            resumeEntries.removeFirst(resumeEntries.count - Self.maxResumeEntries)
        }
        persistResume()
    }

    func resumePosition(for songPath: String, durationMs: Int64) -> Int64? {
        guard durationMs >= Self.minResumeDurationMs else { return nil }
        return resumeEntries.first(where: { $0.songPath == songPath })?.positionMs
    }

    func clearResumePosition(songPath: String) {
        let before = resumeEntries.count
        resumeEntries.removeAll { $0.songPath == songPath }
        if resumeEntries.count != before {
            persistResume()
        }
    }

    func allResumePositions() -> [String: Int64] {
        var map: [String: Int64] = [:]
        for e in resumeEntries { map[e.songPath] = e.positionMs }
        return map
    }

    // MARK: - Bookmarks

    func bookmarks(for songPath: String) -> [PlaybackBookmark] {
        bookmarks
            .filter { $0.songPath == songPath }
            .sorted { $0.positionMs < $1.positionMs }
    }

    @discardableResult
    func addBookmark(songPath: String, positionMs: Int64, createdAt: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        guard !songPath.isEmpty, positionMs > 0 else { return false }
        let duplicate = bookmarks.contains {
            $0.songPath == songPath && abs($0.positionMs - positionMs) < Self.bookmarkDedupThresholdMs
        }
        if duplicate { return false }
        bookmarks.append(PlaybackBookmark(songPath: songPath, positionMs: positionMs, createdAt: createdAt))
        bookmarks.sort {
            if $0.songPath == $1.songPath { return $0.positionMs < $1.positionMs }
            return $0.songPath < $1.songPath
        }
        persistBookmarks()
        return true
    }

    func removeBookmark(_ bookmark: PlaybackBookmark) {
        bookmarks.removeAll { $0.songPath == bookmark.songPath && $0.positionMs == bookmark.positionMs }
        persistBookmarks()
    }

    func clearBookmarks(for songPath: String) {
        bookmarks.removeAll { $0.songPath == songPath }
        persistBookmarks()
    }

    private func load() {
        if let data = defaults.data(forKey: resumeKey),
           let decoded = try? JSONDecoder().decode([ResumeEntry].self, from: data) {
            resumeEntries = decoded
        }
        if let data = defaults.data(forKey: bookmarksKey),
           let decoded = try? JSONDecoder().decode([PlaybackBookmark].self, from: data) {
            bookmarks = decoded
        }
    }

    private func persistResume() {
        if let data = try? JSONEncoder().encode(resumeEntries) {
            defaults.set(data, forKey: resumeKey)
        }
    }

    private func persistBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            defaults.set(data, forKey: bookmarksKey)
        }
    }
}
