import Foundation
import AVFoundation

/// Unified LRC parser & lyrics discovery matching Metro Android's `LyricUtil.kt`, `SynchronizedLyricsLRC`, and `LrcUtils`.
enum LyricsManager {
    private static let offsetRegex = try! NSRegularExpression(pattern: #"\[offset:([+-]?\d+)\]"#, options: [.caseInsensitive])
    private static let tagRegex = try! NSRegularExpression(pattern: #"\[(\d+):(\d{2})(?:[.:](\d{1,3}))?\]"#, options: [])

    static func parseLRC(_ rawText: String) -> SynchronizedLyrics {
        let clean = rawText.replacingOccurrences(of: "\u{FEFF}", with: "")
        var offsetMs: Int64 = 0

        if let match = offsetRegex.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)),
           let r = Range(match.range(at: 1), in: clean),
           let parsed = Int64(clean[r]) {
            offsetMs = parsed
        }

        var rawEntries: [(Int64, String)] = []
        let lines = clean.components(separatedBy: .newlines)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let nsRange = NSRange(line.startIndex..., in: line)
            let matches = tagRegex.matches(in: line, range: nsRange)
            guard !matches.isEmpty else { continue }

            let lastEnd = matches.last!.range.location + matches.last!.range.length
            let textStart = line.index(line.startIndex, offsetBy: min(lastEnd, line.count))
            let lyricText = String(line[textStart...]).trimmingCharacters(in: .whitespaces)

            for m in matches {
                guard let minR = Range(m.range(at: 1), in: line),
                      let secR = Range(m.range(at: 2), in: line),
                      let mins = Int64(line[minR]),
                      let secs = Int64(line[secR]) else { continue }
                var fracMs: Int64 = 0
                if m.range(at: 3).location != NSNotFound, let fracR = Range(m.range(at: 3), in: line) {
                    let fracStr = String(line[fracR])
                    if let val = Int64(fracStr) {
                        switch fracStr.count {
                        case 1: fracMs = val * 100
                        case 2: fracMs = val * 10
                        default: fracMs = val
                        }
                    }
                }
                let timeMs = max(0, (mins * 60 + secs) * 1000 + fracMs + offsetMs)
                rawEntries.append((timeMs, lyricText))
            }
        }

        rawEntries.sort { $0.0 < $1.0 }

        // Merge bilingual entries sharing identical timestamps
        var merged: [LrcEntry] = []
        for (timeMs, text) in rawEntries {
            if let last = merged.last, last.timeMs == timeMs {
                if !text.isEmpty && last.text != text {
                    var updated = merged.removeLast()
                    updated.secondText = text
                    merged.append(updated)
                }
            } else {
                merged.append(LrcEntry(timeMs: timeMs, text: text, secondText: nil))
            }
        }
        return SynchronizedLyrics(entries: merged, offsetMs: offsetMs)
    }

    static func isSynchronized(_ text: String) -> Bool {
        !parseLRC(text).isEmpty
    }

    static var appLyricsFolderURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func defaultLRCURL(for song: Song) -> URL {
        if song.source == .sandbox, let fileURL = song.fileURL {
            return fileURL.deletingPathExtension().appendingPathExtension("lrc")
        }
        let safeName = "\(song.title) - \(song.artistName)"
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return appLyricsFolderURL.appendingPathComponent("\(safeName).lrc")
    }

    /// Resolution order matching Android `LyricUtil.kt`:
    /// 1. Sidecar `.lrc` next to audio file (Sandbox)
    /// 2. `Documents/Lyrics/<title> - <artist>.lrc`
    /// 3. Embedded synced lyrics
    /// 4. Embedded plain lyrics
    static func loadLyrics(for song: Song) -> LyricsBundle {
        // 1. Sidecar .lrc next to file
        if song.source == .sandbox, let fileURL = song.fileURL {
            let sidecar = fileURL.deletingPathExtension().appendingPathExtension("lrc")
            if let text = try? String(contentsOf: sidecar, encoding: .utf8) {
                let parsed = parseLRC(text)
                if !parsed.isEmpty {
                    return LyricsBundle(synchronized: parsed, plainText: text, sidecarURL: sidecar)
                }
            }
        }

        // 2. App Lyrics folder
        let safeName = "\(song.title) - \(song.artistName)"
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let folderLrc = appLyricsFolderURL.appendingPathComponent("\(safeName).lrc")
        if let text = try? String(contentsOf: folderLrc, encoding: .utf8) {
            let parsed = parseLRC(text)
            if !parsed.isEmpty {
                return LyricsBundle(synchronized: parsed, plainText: text, sidecarURL: folderLrc)
            }
        }

        // 3 & 4. Embedded lyrics via AVAsset / AudioTagEngine
        if let embedded = readEmbeddedLyrics(for: song), !embedded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = parseLRC(embedded)
            if !parsed.isEmpty {
                return LyricsBundle(synchronized: parsed, plainText: embedded, sidecarURL: nil)
            }
            return LyricsBundle(synchronized: nil, plainText: embedded, sidecarURL: nil)
        }

        return LyricsBundle(synchronized: nil, plainText: nil, sidecarURL: nil)
    }

    static func saveSyncedLyrics(_ lrcContent: String, for song: Song) throws -> URL {
        let targetURL = defaultLRCURL(for: song)
        try FileManager.default.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try lrcContent.write(to: targetURL, atomically: true, encoding: .utf8)
        return targetURL
    }

    private static func readEmbeddedLyrics(for song: Song) -> String? {
        guard let url = song.fileURL else { return nil }
        let asset = AVURLAsset(url: url)
        if let lyrics = asset.lyrics, !lyrics.isEmpty {
            return lyrics
        }
        for format in asset.availableMetadataFormats {
            for item in asset.metadata(forFormat: format) {
                if let keyStr = item.key as? String {
                    let lower = keyStr.lowercased()
                    if lower == "uslt" || lower == "sylt" || lower == "©lyr" || lower == "lyrics" {
                        if let val = item.stringValue, !val.isEmpty {
                            return val
                        }
                    }
                }
            }
        }
        return nil
    }
}
