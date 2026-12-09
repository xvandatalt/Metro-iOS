import Foundation

/// Exact port of Metro Android's `PlaylistFileImporter.kt` (M3U, M3U8, PLS, XSPF, WPL, ASX) & `M3UWriter.kt`.
enum PlaylistFileImporter {
    static func parsePaths(content: String, fileExtension: String) -> [String] {
        let clean = content.replacingOccurrences(of: "\u{FEFF}", with: "")
        let ext = fileExtension.lowercased()
        let rawEntries: [String]
        switch ext {
        case "pls":
            rawEntries = parsePLS(clean)
        case "xspf":
            rawEntries = parseTagValues(clean, pattern: #"<location>(.*?)</location>"#)
        case "wpl":
            rawEntries = parseTagValues(clean, pattern: #"<media\b[^>]*\bsrc\s*=\s*["']([^"']+)["']"#)
        case "asx":
            rawEntries = parseTagValues(clean, pattern: #"<ref\b[^>]*\bhref\s*=\s*["']([^"']+)["']"#)
        default: // m3u, m3u8, etc.
            rawEntries = clean
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        }
        return rawEntries.map { normalizeEntry($0) }.filter { !$0.isEmpty }
    }

    static func matchSongs(entries: [String], library: [Song]) -> [Song] {
        var byNormalizedPath: [String: Song] = [:]
        var byFileName: [String: [Song]] = [:]

        for song in library {
            let norm = normalizePath(song.dataPath)
            byNormalizedPath[norm] = song
            let fname = (norm as NSString).lastPathComponent.lowercased()
            if !fname.isEmpty {
                byFileName[fname, default: []].append(song)
            }
        }

        var matched: [Song] = []
        var seenIds = Set<String>()

        for entry in entries {
            let normEntry = normalizePath(entry)
            var found: Song? = byNormalizedPath[normEntry]
            if found == nil {
                // Suffix match for relative paths under Documents
                found = library.first { normalizePath($0.dataPath).hasSuffix("/" + normEntry) || normalizePath($0.dataPath) == normEntry }
            }
            if found == nil {
                let fname = (normEntry as NSString).lastPathComponent.lowercased()
                if let candidates = byFileName[fname], candidates.count == 1 {
                    found = candidates.first
                }
            }
            if let song = found, !seenIds.contains(song.id) {
                seenIds.insert(song.id)
                matched.append(song)
            }
        }
        return matched
    }

    /// Port of `M3UWriter.kt` — writes Extended M3U with duration in milliseconds matching Android Metro.
    static func writeM3U(songs: [Song]) -> String {
        var lines = ["#EXTM3U"]
        for song in songs {
            lines.append("#EXTINF:\(song.durationMs),\(song.artistName) - \(song.title)")
            lines.append(song.dataPath)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func parsePLS(_ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"(?im)^File(\d+)=(.+)$"#, options: []) else {
            return []
        }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var indexed: [(Int, String)] = []
        for m in matches {
            guard let idxR = Range(m.range(at: 1), in: text),
                  let valR = Range(m.range(at: 2), in: text),
                  let idx = Int(text[idxR]) else { continue }
            indexed.append((idx, String(text[valR]).trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return indexed.sorted { $0.0 < $1.0 }.map(\.1)
    }

    private static func parseTagValues(_ text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return []
        }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        return matches.compactMap { m -> String? in
            guard let r = Range(m.range(at: 1), in: text) else { return nil }
            return String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func normalizeEntry(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 {
            s = String(s.dropFirst().dropLast())
        }
        s = s
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
        if let decoded = s.removingPercentEncoding {
            s = decoded
        }
        if s.lowercased().hasPrefix("file://") {
            s = String(s.dropFirst(7))
        }
        return s.replacingOccurrences(of: "\\", with: "/")
    }

    private static func normalizePath(_ path: String) -> String {
        var p = path.replacingOccurrences(of: "\\", with: "/").lowercased()
        while p.contains("//") {
            p = p.replacingOccurrences(of: "//", with: "/")
        }
        return p
    }
}
