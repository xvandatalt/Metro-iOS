import Foundation

struct LrcEntry: Identifiable, Equatable {
    let timeMs: Int64
    let text: String
    var secondText: String?

    var id: String { "\(timeMs)-\(text.hashValue)" }
}

struct SynchronizedLyrics: Equatable {
    let entries: [LrcEntry]
    let offsetMs: Int64

    var isEmpty: Bool { entries.isEmpty }

    /// Binary search for active line index at given playback time (ms).
    /// Matches Metro Android's `CoverLrcView` (+300ms lookahead optional) and `LrcView` (0ms).
    func activeIndex(at timeMs: Int64, lookaheadMs: Int64 = 0) -> Int {
        guard !entries.isEmpty else { return -1 }
        let target = timeMs + lookaheadMs
        if target < entries[0].timeMs { return -1 }
        var low = 0
        var high = entries.count - 1
        var result = 0
        while low <= high {
            let mid = (low + high) / 2
            if entries[mid].timeMs <= target {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }

    func activeLine(at timeMs: Int64, lookaheadMs: Int64 = 300) -> String? {
        let idx = activeIndex(at: timeMs, lookaheadMs: lookaheadMs)
        guard idx >= 0, idx < entries.count else { return nil }
        return entries[idx].text
    }
}

struct LyricsBundle: Equatable {
    let synchronized: SynchronizedLyrics?
    let plainText: String?
    let sidecarURL: URL?

    var hasSynchronized: Bool {
        synchronized != nil && !(synchronized?.isEmpty ?? true)
    }

    var hasAny: Bool {
        hasSynchronized || !(plainText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
}
