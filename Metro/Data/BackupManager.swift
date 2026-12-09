import Foundation
import ZIPFoundation

struct LibraryBackupPayload: Codable {
    let version: Int
    let blacklistPaths: [String]
    let history: [HistoryItem]
    let playCounts: [PlayCountItem]
    let playingQueuePaths: [String]
    let originalPlayingQueuePaths: [String]
    let queuePosition: Int
    let positionInTrackMs: Int64
    let hiddenSongIds: [String]

    struct HistoryItem: Codable {
        let dataPath: String
        let timePlayed: TimeInterval
    }

    struct PlayCountItem: Codable {
        let dataPath: String
        let playCount: Int
        let lastPlayed: TimeInterval
    }
}

/// Exact port of Metro Android's `BackupHelper.kt` (`.rmbak` ZIP archives with 5 BackupContent categories).
enum BackupManager {
    static var backupsDirectoryURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func listBackups() -> [URL] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: backupsDirectoryURL, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        return items
            .filter { $0.pathExtension.lowercased() == "rmbak" }
            .sorted {
                let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return d1 > d2
            }
    }

    static func defaultBackupName() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "dd-MMM yyyy HHmmss"
        return fmt.string(from: Date())
    }

    @MainActor
    static func createBackup(name: String, library: LibraryStore, playback: PlaybackController) throws -> URL {
        let sanitized = name
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = sanitized.isEmpty ? defaultBackupName() : sanitized
        let destURL = backupsDirectoryURL.appendingPathComponent("\(finalName).rmbak")

        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("metro-bak-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        // 1. Playlists (.m3u)
        let plDir = staging.appendingPathComponent("Playlists", isDirectory: true)
        try fm.createDirectory(at: plDir, withIntermediateDirectories: true)
        for pl in library.playlists {
            let plSongs = library.songs(in: pl)
            let m3u = PlaylistFileImporter.writeM3U(songs: plSongs)
            let safePl = pl.name.replacingOccurrences(of: "/", with: "_")
            try m3u.write(to: plDir.appendingPathComponent("\(safePl).m3u"), atomically: true, encoding: .utf8)
        }

        // 2. Settings (prefs/settings.json)
        let prefsDir = staging.appendingPathComponent("prefs", isDirectory: true)
        try fm.createDirectory(at: prefsDir, withIntermediateDirectories: true)
        let settingsDict = PreferencesStore.shared.exportSettingsDictionary()
        if JSONSerialization.isValidJSONObject(settingsDict) {
            let jsonData = try JSONSerialization.data(withJSONObject: settingsDict, options: [.prettyPrinted])
            try jsonData.write(to: prefsDir.appendingPathComponent("settings.json"))
        }

        // 3. User Images
        let userImgDir = staging.appendingPathComponent("userImages", isDirectory: true)
        try fm.createDirectory(at: userImgDir, withIntermediateDirectories: true)
        let imgStore = UserImagesStore.shared
        if fm.fileExists(atPath: imgStore.profileURL.path) {
            try? fm.copyItem(at: imgStore.profileURL, to: userImgDir.appendingPathComponent("profile.jpg"))
        }
        if fm.fileExists(atPath: imgStore.bannerURL.path) {
            try? fm.copyItem(at: imgStore.bannerURL, to: userImgDir.appendingPathComponent("banner.jpg"))
        }

        // 4. Library Data JSON (blacklist, history, play counts, queues, hidden songs)
        let libDir = staging.appendingPathComponent("libraryData", isDirectory: true)
        try fm.createDirectory(at: libDir, withIntermediateDirectories: true)
        let db = MetroDatabase.shared
        let byId = library.songsById
        let historyItems = db.fetchHistory().compactMap { row -> LibraryBackupPayload.HistoryItem? in
            guard let s = byId[row.songId] else { return nil }
            return LibraryBackupPayload.HistoryItem(dataPath: s.dataPath, timePlayed: row.timePlayed)
        }
        let playCountItems = db.fetchPlayCounts(limit: 500).compactMap { row -> LibraryBackupPayload.PlayCountItem? in
            guard let s = byId[row.songId] else { return nil }
            return LibraryBackupPayload.PlayCountItem(dataPath: s.dataPath, playCount: row.playCount, lastPlayed: row.lastPlayed)
        }
        let payload = LibraryBackupPayload(
            version: 1,
            blacklistPaths: db.fetchBlacklistPaths(),
            history: historyItems,
            playCounts: playCountItems,
            playingQueuePaths: playback.playingQueue.map(\.dataPath),
            originalPlayingQueuePaths: playback.originalPlayingQueue.map(\.dataPath),
            queuePosition: playback.currentIndex,
            positionInTrackMs: playback.currentTimeMs,
            hiddenSongIds: Array(HiddenSongsStore.shared.hiddenSongIds)
        )
        let payloadData = try JSONEncoder().encode(payload)
        try payloadData.write(to: libDir.appendingPathComponent("library-data.json"))

        if fm.fileExists(atPath: destURL.path) {
            try fm.removeItem(at: destURL)
        }
        try fm.zipItem(at: staging, to: destURL, shouldKeepParent: false)
        return destURL
    }

    @MainActor
    static func restoreBackup(
        from zipURL: URL,
        contents: Set<BackupContent>,
        library: LibraryStore,
        playback: PlaybackController
    ) throws {
        let accessed = zipURL.startAccessingSecurityScopedResource()
        defer { if accessed { zipURL.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let extractDir = fm.temporaryDirectory.appendingPathComponent("metro-restore-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: extractDir) }

        try fm.unzipItem(at: zipURL, to: extractDir)

        let byPath = Dictionary(uniqueKeysWithValues: library.songs.map { ($0.dataPath.lowercased(), $0) })

        if contents.contains(.playlists) {
            let plDir = extractDir.appendingPathComponent("Playlists")
            if let files = try? fm.contentsOfDirectory(at: plDir, includingPropertiesForKeys: nil) {
                for f in files where f.pathExtension.lowercased() == "m3u" {
                    if let content = try? String(contentsOf: f, encoding: .utf8) {
                        let entries = PlaylistFileImporter.parsePaths(content: content, fileExtension: "m3u")
                        let matched = PlaylistFileImporter.matchSongs(entries: entries, library: library.songs)
                        let plName = f.deletingPathExtension().lastPathComponent
                        if !matched.isEmpty {
                            library.createPlaylist(name: plName, songs: matched)
                        }
                    }
                }
            }
        }

        if contents.contains(.settings) {
            let settingsFile = extractDir.appendingPathComponent("prefs/settings.json")
            if let data = try? Data(contentsOf: settingsFile),
               let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                PreferencesStore.shared.importSettingsDictionary(dict)
            }
        }

        if contents.contains(.userImages) {
            let userImgDir = extractDir.appendingPathComponent("userImages")
            let imgStore = UserImagesStore.shared
            let prof = userImgDir.appendingPathComponent("profile.jpg")
            if fm.fileExists(atPath: prof.path) {
                try? fm.removeItem(at: imgStore.profileURL)
                try? fm.copyItem(at: prof, to: imgStore.profileURL)
            }
            let ban = userImgDir.appendingPathComponent("banner.jpg")
            if fm.fileExists(atPath: ban.path) {
                try? fm.removeItem(at: imgStore.bannerURL)
                try? fm.copyItem(at: ban, to: imgStore.bannerURL)
            }
            imgStore.reload()
        }

        if contents.contains(.libraryData) {
            let libFile = extractDir.appendingPathComponent("libraryData/library-data.json")
            if let data = try? Data(contentsOf: libFile),
               let payload = try? JSONDecoder().decode(LibraryBackupPayload.self, from: data) {
                let db = MetroDatabase.shared
                db.replaceBlacklistPaths(payload.blacklistPaths)
                let historyRows = payload.history.compactMap { item -> (String, TimeInterval)? in
                    guard let s = byPath[item.dataPath.lowercased()] else { return nil }
                    return (s.id, item.timePlayed)
                }
                db.clearHistory()
                db.restoreHistory(historyRows)

                let pcRows = payload.playCounts.compactMap { item -> (String, Int, TimeInterval)? in
                    guard let s = byPath[item.dataPath.lowercased()] else { return nil }
                    return (s.id, item.playCount, item.lastPlayed)
                }
                db.replacePlayCounts(pcRows)

                let restoredQueue = payload.playingQueuePaths.compactMap { byPath[$0.lowercased()] }
                if !restoredQueue.isEmpty {
                    let pos = max(0, min(restoredQueue.count - 1, payload.queuePosition))
                    playback.openQueue(restoredQueue, startIndex: pos, autoPlay: false)
                    playback.seek(toMs: payload.positionInTrackMs)
                }
            }
        }

        library.rescan()
    }
}
