import Foundation
import AVFoundation

/// Exact port of Metro Android's `ReplayGainUtil.kt`:
/// Reads REPLAYGAIN_TRACK_GAIN / REPLAYGAIN_ALBUM_GAIN, clamps to [-24 dB, 0 dB], converts via 10^(dB/20).
final class ReplayGainUtil {
    static let shared = ReplayGainUtil()

    private var cache: [String: Float] = [:]
    private let lock = NSLock()
    private static let dbRegex = try! NSRegularExpression(pattern: #"[-+]?\d+(?:[.,]\d+)?"#, options: [])

    private init() {}

    func multiplier(for song: Song, mode: ReplayGainMode) -> Float {
        guard mode != .off, let url = song.fileURL else { return 1.0 }
        let cacheKey = "\(song.dataPath):\(song.dateModified):\(mode.rawValue)"
        lock.lock()
        if let cached = cache[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let tags = readReplayGainTags(from: url)
        let db: Float?
        switch mode {
        case .off:
            db = nil
        case .track:
            db = tags.trackGainDb
        case .album:
            db = tags.albumGainDb ?? tags.trackGainDb
        }

        let mult = Self.linearMultiplier(fromGainDb: db)
        lock.lock()
        cache[cacheKey] = mult
        lock.unlock()
        return mult
    }

    static func parseGainDb(from raw: String) -> Float? {
        let range = NSRange(raw.startIndex..., in: raw)
        guard let match = dbRegex.firstMatch(in: raw, range: range),
              let r = Range(match.range, in: raw) else {
            return nil
        }
        let normalized = raw[r].replacingOccurrences(of: ",", with: ".")
        return Float(normalized)
    }

    static func linearMultiplier(fromGainDb db: Float?) -> Float {
        guard let db = db else { return 1.0 }
        let clamped = max(-24.0, min(0.0, db))
        return pow(10.0, clamped / 20.0)
    }

    func clearCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }

    private func readReplayGainTags(from url: URL) -> (trackGainDb: Float?, albumGainDb: Float?) {
        let asset = AVURLAsset(url: url)
        var trackDb: Float?
        var albumDb: Float?

        for format in asset.availableMetadataFormats {
            for item in asset.metadata(forFormat: format) {
                let rawKey = (item.key as? String ?? item.identifier?.rawValue ?? "").lowercased()
                let extraInfo = (item.extraAttributes?[.info] as? String ?? "").lowercased()
                let value = item.stringValue ?? ""
                guard !value.isEmpty else { continue }

                if rawKey.contains("replaygain_track_gain") || extraInfo.contains("replaygain_track_gain") {
                    trackDb = Self.parseGainDb(from: value)
                } else if rawKey.contains("replaygain_album_gain") || extraInfo.contains("replaygain_album_gain") {
                    albumDb = Self.parseGainDb(from: value)
                }
            }
        }
        return (trackDb, albumDb)
    }
}
