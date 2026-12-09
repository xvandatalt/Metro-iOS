import Foundation
import SQLite3

/// Unified SQLite3 database replacing Android's Room (`playlist.db`) + 4 legacy SQLite DBs
/// (`blacklist.db`, `history.db`, `song_play_count.db`, `music_playback_state.db`).
final class MetroDatabase {
    static let shared = MetroDatabase()

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "io.github.xvandatalt.metro.db", qos: .userInitiated)
    private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        let dbURL = appSupport.appendingPathComponent("metro.sqlite")
        openDatabase(at: dbURL.path)
        createTables()
    }

    init(inMemory: Bool) {
        openDatabase(at: inMemory ? ":memory:" : ":memory:")
        createTables()
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    private func openDatabase(at path: String) {
        if sqlite3_open(path, &db) != SQLITE_OK {
            db = nil
        }
    }

    private func exec(_ sql: String) {
        guard let db = db else { return }
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    private func createTables() {
        exec("""
        CREATE TABLE IF NOT EXISTS playlists (
            playlist_id INTEGER PRIMARY KEY AUTOINCREMENT,
            playlist_name TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS playlist_songs (
            song_key INTEGER PRIMARY KEY AUTOINCREMENT,
            playlist_id INTEGER NOT NULL,
            song_id TEXT NOT NULL,
            UNIQUE(playlist_id, song_id) ON CONFLICT REPLACE
        );
        CREATE TABLE IF NOT EXISTS history (
            song_id TEXT PRIMARY KEY,
            time_played REAL NOT NULL
        );
        CREATE TABLE IF NOT EXISTS play_counts (
            song_id TEXT PRIMARY KEY,
            play_count INTEGER NOT NULL DEFAULT 0,
            last_played REAL NOT NULL DEFAULT 0,
            weighted_score REAL NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS blacklist (
            path TEXT PRIMARY KEY
        );
        CREATE TABLE IF NOT EXISTS playing_queue (
            idx INTEGER PRIMARY KEY,
            song_id TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS original_playing_queue (
            idx INTEGER PRIMARY KEY,
            song_id TEXT NOT NULL
        );
        """)
    }

    // MARK: - Playlists

    func fetchPlaylists() -> [MetroPlaylist] {
        queue.sync {
            guard let db = db else { return [] }
            var playlists: [MetroPlaylist] = []
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT playlist_id, playlist_name FROM playlists ORDER BY playlist_id ASC", -1, &stmt, nil) == SQLITE_OK {
                while sqlite3_step(stmt) == SQLITE_ROW {
                    let id = sqlite3_column_int64(stmt, 0)
                    let name = String(cString: sqlite3_column_text(stmt, 1))
                    playlists.append(MetroPlaylist(id: id, name: name, songIds: []))
                }
            }
            sqlite3_finalize(stmt)

            for i in playlists.indices {
                var songStmt: OpaquePointer?
                var ids: [String] = []
                if sqlite3_prepare_v2(db, "SELECT song_id FROM playlist_songs WHERE playlist_id = ? ORDER BY song_key ASC", -1, &songStmt, nil) == SQLITE_OK {
                    sqlite3_bind_int64(songStmt, 1, playlists[i].id)
                    while sqlite3_step(songStmt) == SQLITE_ROW {
                        ids.append(String(cString: sqlite3_column_text(songStmt, 0)))
                    }
                }
                sqlite3_finalize(songStmt)
                playlists[i].songIds = ids
            }
            return playlists
        }
    }

    @discardableResult
    func createPlaylist(name: String, songIds: [String] = []) -> Int64 {
        queue.sync {
            guard let db = db else { return -1 }
            var stmt: OpaquePointer?
            var newId: Int64 = -1
            if sqlite3_prepare_v2(db, "INSERT INTO playlists (playlist_name) VALUES (?)", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, name, -1, SQLITE_TRANSIENT)
                if sqlite3_step(stmt) == SQLITE_DONE {
                    newId = sqlite3_last_insert_rowid(db)
                }
            }
            sqlite3_finalize(stmt)
            if newId > 0 && !songIds.isEmpty {
                insertSongsLocked(songIds, playlistId: newId)
            }
            return newId
        }
    }

    func renamePlaylist(id: Int64, newName: String) {
        queue.sync {
            guard let db = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "UPDATE playlists SET playlist_name = ? WHERE playlist_id = ?", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, newName, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int64(stmt, 2, id)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func deletePlaylist(id: Int64) {
        queue.sync {
            guard let db = db else { return }
            var s1: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM playlist_songs WHERE playlist_id = ?", -1, &s1, nil) == SQLITE_OK {
                sqlite3_bind_int64(s1, 1, id)
                sqlite3_step(s1)
            }
            sqlite3_finalize(s1)
            var s2: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM playlists WHERE playlist_id = ?", -1, &s2, nil) == SQLITE_OK {
                sqlite3_bind_int64(s2, 1, id)
                sqlite3_step(s2)
            }
            sqlite3_finalize(s2)
        }
    }

    func addSongs(_ songIds: [String], toPlaylist playlistId: Int64) {
        queue.sync {
            insertSongsLocked(songIds, playlistId: playlistId)
        }
    }

    func removeSong(_ songId: String, fromPlaylist playlistId: Int64) {
        queue.sync {
            guard let db = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM playlist_songs WHERE playlist_id = ? AND song_id = ?", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_int64(stmt, 1, playlistId)
                sqlite3_bind_text(stmt, 2, songId, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func replacePlaylistSongs(playlistId: Int64, orderedSongIds: [String]) {
        queue.sync {
            guard let db = db else { return }
            var del: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM playlist_songs WHERE playlist_id = ?", -1, &del, nil) == SQLITE_OK {
                sqlite3_bind_int64(del, 1, playlistId)
                sqlite3_step(del)
            }
            sqlite3_finalize(del)
            insertSongsLocked(orderedSongIds, playlistId: playlistId)
        }
    }

    private func insertSongsLocked(_ songIds: [String], playlistId: Int64) {
        guard let db = db else { return }
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO playlist_songs (playlist_id, song_id) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK {
            for sid in songIds {
                sqlite3_reset(stmt)
                sqlite3_bind_int64(stmt, 1, playlistId)
                sqlite3_bind_text(stmt, 2, sid, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
        }
        sqlite3_finalize(stmt)
    }

    // MARK: - History (Limit 100 matching Metro Android)

    func recordHistory(songId: String, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        queue.sync {
            guard let db = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO history (song_id, time_played) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, songId, -1, SQLITE_TRANSIENT)
                sqlite3_bind_double(stmt, 2, timestamp)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
            exec("DELETE FROM history WHERE song_id NOT IN (SELECT song_id FROM history ORDER BY time_played DESC LIMIT 100);")
        }
    }

    func fetchHistory() -> [(songId: String, timePlayed: TimeInterval)] {
        queue.sync {
            guard let db = db else { return [] }
            var results: [(String, TimeInterval)] = []
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT song_id, time_played FROM history ORDER BY time_played DESC LIMIT 100", -1, &stmt, nil) == SQLITE_OK {
                while sqlite3_step(stmt) == SQLITE_ROW {
                    let sid = String(cString: sqlite3_column_text(stmt, 0))
                    let ts = sqlite3_column_double(stmt, 1)
                    results.append((sid, ts))
                }
            }
            sqlite3_finalize(stmt)
            return results
        }
    }

    func clearHistory() {
        queue.sync { exec("DELETE FROM history;") }
    }

    func restoreHistory(_ entries: [(songId: String, timePlayed: TimeInterval)]) {
        queue.sync {
            guard let db = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO history (song_id, time_played) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK {
                for entry in entries {
                    sqlite3_reset(stmt)
                    sqlite3_bind_text(stmt, 1, entry.songId, -1, SQLITE_TRANSIENT)
                    sqlite3_bind_double(stmt, 2, entry.timePlayed)
                    sqlite3_step(stmt)
                }
            }
            sqlite3_finalize(stmt)
        }
    }

    // MARK: - Play Counts (Top Tracks)

    func bumpPlayCount(songId: String, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        queue.sync {
            guard let db = db else { return }
            var stmt: OpaquePointer?
            let sql = """
            INSERT INTO play_counts (song_id, play_count, last_played, weighted_score)
            VALUES (?, 1, ?, 75.0)
            ON CONFLICT(song_id) DO UPDATE SET
                play_count = play_count + 1,
                last_played = excluded.last_played,
                weighted_score = weighted_score * 0.96 + 75.0;
            """
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, songId, -1, SQLITE_TRANSIENT)
                sqlite3_bind_double(stmt, 2, timestamp)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func fetchPlayCounts(limit: Int = 99) -> [(songId: String, playCount: Int, lastPlayed: TimeInterval, score: Double)] {
        queue.sync {
            guard let db = db else { return [] }
            var results: [(String, Int, TimeInterval, Double)] = []
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT song_id, play_count, last_played, weighted_score FROM play_counts ORDER BY play_count DESC, weighted_score DESC LIMIT ?", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_int(stmt, 1, Int32(limit))
                while sqlite3_step(stmt) == SQLITE_ROW {
                    let sid = String(cString: sqlite3_column_text(stmt, 0))
                    let count = Int(sqlite3_column_int(stmt, 1))
                    let last = sqlite3_column_double(stmt, 2)
                    let score = sqlite3_column_double(stmt, 3)
                    results.append((sid, count, last, score))
                }
            }
            sqlite3_finalize(stmt)
            return results
        }
    }

    func replacePlayCounts(_ entries: [(songId: String, playCount: Int, lastPlayed: TimeInterval)]) {
        queue.sync {
            exec("DELETE FROM play_counts;")
            guard let db = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO play_counts (song_id, play_count, last_played, weighted_score) VALUES (?, ?, ?, ?)", -1, &stmt, nil) == SQLITE_OK {
                for e in entries {
                    sqlite3_reset(stmt)
                    sqlite3_bind_text(stmt, 1, e.songId, -1, SQLITE_TRANSIENT)
                    sqlite3_bind_int(stmt, 2, Int32(e.playCount))
                    sqlite3_bind_double(stmt, 3, e.lastPlayed)
                    sqlite3_bind_double(stmt, 4, Double(e.playCount) * 50.0)
                    sqlite3_step(stmt)
                }
            }
            sqlite3_finalize(stmt)
        }
    }

    // MARK: - Folder Blacklist

    func fetchBlacklistPaths() -> [String] {
        queue.sync {
            guard let db = db else { return [] }
            var paths: [String] = []
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT path FROM blacklist ORDER BY path ASC", -1, &stmt, nil) == SQLITE_OK {
                while sqlite3_step(stmt) == SQLITE_ROW {
                    paths.append(String(cString: sqlite3_column_text(stmt, 0)))
                }
            }
            sqlite3_finalize(stmt)
            return paths
        }
    }

    func addBlacklistPath(_ rawPath: String) {
        let normalized = normalizeFolderPath(rawPath)
        guard !normalized.isEmpty else { return }
        queue.sync {
            let existing = fetchBlacklistPathsLocked()
            // Ignore if a parent folder is already blacklisted
            if existing.contains(where: { normalized == $0 || normalized.hasPrefix($0 + "/") }) {
                return
            }
            // Remove children superseded by this parent
            guard let db = db else { return }
            for old in existing where old.hasPrefix(normalized + "/") {
                deleteBlacklistPathLocked(old)
            }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO blacklist (path) VALUES (?)", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, normalized, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func removeBlacklistPath(_ path: String) {
        queue.sync { deleteBlacklistPathLocked(normalizeFolderPath(path)) }
    }

    func clearBlacklist() {
        queue.sync { exec("DELETE FROM blacklist;") }
    }

    func replaceBlacklistPaths(_ paths: [String]) {
        clearBlacklist()
        for p in paths { addBlacklistPath(p) }
    }

    private func fetchBlacklistPathsLocked() -> [String] {
        guard let db = db else { return [] }
        var paths: [String] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT path FROM blacklist", -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                paths.append(String(cString: sqlite3_column_text(stmt, 0)))
            }
        }
        sqlite3_finalize(stmt)
        return paths
    }

    private func deleteBlacklistPathLocked(_ path: String) {
        guard let db = db else { return }
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM blacklist WHERE path = ?", -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, path, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)
    }

    private func normalizeFolderPath(_ path: String) -> String {
        var p = path.replacingOccurrences(of: "\\", with: "/")
        while p.hasSuffix("/") && p.count > 1 { p.removeLast() }
        return p
    }

    // MARK: - Queue Persistence

    func saveQueues(playing: [String], original: [String]) {
        queue.async { [weak self] in
            guard let self = self, let db = self.db else { return }
            self.exec("DELETE FROM playing_queue; DELETE FROM original_playing_queue;")
            var s1: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT INTO playing_queue (idx, song_id) VALUES (?, ?)", -1, &s1, nil) == SQLITE_OK {
                for (i, sid) in playing.enumerated() {
                    sqlite3_reset(s1)
                    sqlite3_bind_int(s1, 1, Int32(i))
                    sqlite3_bind_text(s1, 2, sid, -1, self.SQLITE_TRANSIENT)
                    sqlite3_step(s1)
                }
            }
            sqlite3_finalize(s1)
            var s2: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT INTO original_playing_queue (idx, song_id) VALUES (?, ?)", -1, &s2, nil) == SQLITE_OK {
                for (i, sid) in original.enumerated() {
                    sqlite3_reset(s2)
                    sqlite3_bind_int(s2, 1, Int32(i))
                    sqlite3_bind_text(s2, 2, sid, -1, self.SQLITE_TRANSIENT)
                    sqlite3_step(s2)
                }
            }
            sqlite3_finalize(s2)
        }
    }

    func loadQueues() -> (playing: [String], original: [String]) {
        queue.sync {
            guard let db = db else { return ([], []) }
            func read(_ table: String) -> [String] {
                var arr: [String] = []
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT song_id FROM \(table) ORDER BY idx ASC", -1, &stmt, nil) == SQLITE_OK {
                    while sqlite3_step(stmt) == SQLITE_ROW {
                        arr.append(String(cString: sqlite3_column_text(stmt, 0)))
                    }
                }
                sqlite3_finalize(stmt)
                return arr
            }
            return (read("playing_queue"), read("original_playing_queue"))
        }
    }
}
