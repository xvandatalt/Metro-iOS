import XCTest
import UIKit
@testable import Metro

final class MetroCoreTests: XCTestCase {

    // MARK: - Vietnamese Accent-Insensitive Search

    func testVietnameseAccentInsensitiveSearch() {
        XCTAssertTrue(VietnameseSearchEngine.matches(candidate: "Đen Vâu - Lối Nhỏ", query: "den vau"))
        XCTAssertTrue(VietnameseSearchEngine.matches(candidate: "Đường Tôi Chở Em Về", query: "duong toi cho em"))
        XCTAssertTrue(VietnameseSearchEngine.matches(candidate: "Sơn Tùng M-TP", query: "son tung"))
        // Accented query preserves diacritics precision
        XCTAssertTrue(VietnameseSearchEngine.matches(candidate: "Đường Tôi Chở Em Về", query: "đường"))
        XCTAssertFalse(VietnameseSearchEngine.matches(candidate: "Dương Domic", query: "đường"))
    }

    // MARK: - LRC Parser & Binary Search

    func testLrcParsingMultiTimestampAndOffset() {
        let sample = """
        \u{FEFF}[offset:500]
        [00:10.00][01:05.50]Chorus Line
        [00:20.250]Verse Line
        [00:20.250]Translated Verse
        """
        let parsed = LyricsManager.parseLRC(sample)
        XCTAssertEqual(parsed.offsetMs, 500)
        XCTAssertEqual(parsed.entries.count, 3)
        XCTAssertEqual(parsed.entries[0].timeMs, 10_500)
        XCTAssertEqual(parsed.entries[0].text, "Chorus Line")
        XCTAssertEqual(parsed.entries[1].timeMs, 20_750)
        XCTAssertEqual(parsed.entries[1].text, "Verse Line")
        XCTAssertEqual(parsed.entries[1].secondText, "Translated Verse")
        XCTAssertEqual(parsed.entries[2].timeMs, 66_000)

        XCTAssertEqual(parsed.activeIndex(at: 5_000), -1)
        XCTAssertEqual(parsed.activeIndex(at: 10_500), 0)
        XCTAssertEqual(parsed.activeIndex(at: 25_000), 1)
        XCTAssertEqual(parsed.activeIndex(at: 70_000), 2)
    }

    // MARK: - Playlist Importer (6 Formats) & M3U Writer

    func testPlaylistImporterAllFormats() {
        let m3u = "#EXTM3U\n#EXTINF:180000,A - B\nMusic/song1.mp3\nMusic/song2.flac"
        XCTAssertEqual(PlaylistFileImporter.parsePaths(content: m3u, fileExtension: "m3u"), ["Music/song1.mp3", "Music/song2.flac"])

        let pls = "[playlist]\nFile2=b.mp3\nFile1=a.mp3\nNumberOfEntries=2"
        XCTAssertEqual(PlaylistFileImporter.parsePaths(content: pls, fileExtension: "pls"), ["a.mp3", "b.mp3"])

        let xspf = "<playlist><trackList><track><location>file:///Music/Rock%20%26%20Roll.mp3</location></track></trackList></playlist>"
        XCTAssertEqual(PlaylistFileImporter.parsePaths(content: xspf, fileExtension: "xspf"), ["/Music/Rock & Roll.mp3"])

        let wpl = "<smil><body><seq><media src=\"Folder\\Track.m4a\"/></seq></body></smil>"
        XCTAssertEqual(PlaylistFileImporter.parsePaths(content: wpl, fileExtension: "wpl"), ["Folder/Track.m4a"])

        let asx = "<asx><entry><ref href=\"Songs/Demo.wav\"/></entry></asx>"
        XCTAssertEqual(PlaylistFileImporter.parsePaths(content: asx, fileExtension: "asx"), ["Songs/Demo.wav"])
    }

    func testM3UWriterDurationMilliseconds() {
        let s = Song(
            id: "doc:a.mp3", source: .sandbox, persistentMediaID: nil,
            title: "Hello", trackNumber: 1, discNumber: 1, year: 2025,
            durationMs: 215_000, dataPath: "Music/a.mp3",
            dateAdded: 0, dateModified: 0, albumId: "a", albumName: "Alb",
            artistId: "ar", artistName: "Artist", composer: "", albumArtist: "",
            genreName: "Pop", fileFormat: "MP3", bitrateKbps: 320, sampleRateHz: 44100, fileSizeBytes: 5_000_000
        )
        let out = PlaylistFileImporter.writeM3U(songs: [s])
        XCTAssertTrue(out.contains("#EXTM3U"))
        XCTAssertTrue(out.contains("#EXTINF:215000,Artist - Hello"))
        XCTAssertTrue(out.contains("Music/a.mp3"))
    }

    // MARK: - ReplayGain

    func testReplayGainParsingAndClamping() {
        XCTAssertEqual(ReplayGainUtil.parseGainDb(from: "-6.50 dB"), -6.5)
        XCTAssertEqual(ReplayGainUtil.parseGainDb(from: "-3,25 dB"), -3.25)
        // Positive gain clamped to 0 dB -> 1.0 multiplier (no clipping)
        XCTAssertEqual(ReplayGainUtil.linearMultiplier(fromGainDb: 4.0), 1.0, accuracy: 0.0001)
        // -6 dB ~= 0.5012
        XCTAssertEqual(ReplayGainUtil.linearMultiplier(fromGainDb: -6.0), 0.501187, accuracy: 0.001)
        // Below -24 dB clamped to -24 dB
        XCTAssertEqual(
            ReplayGainUtil.linearMultiplier(fromGainDb: -40.0),
            ReplayGainUtil.linearMultiplier(fromGainDb: -24.0),
            accuracy: 0.0001
        )
    }

    // MARK: - PlaybackPositionStore (Resume >= 10m & Bookmarks +-1s)

    func testResumePositionsAndBookmarks() {
        let suite = UserDefaults(suiteName: "MetroTests.\(UUID().uuidString)")!
        let store = PlaybackPositionStore(defaults: suite)

        // Track < 10 min should not save resume position
        store.saveResumePosition(songPath: "short.mp3", durationMs: 300_000, positionMs: 120_000)
        XCTAssertNil(store.resumePosition(for: "short.mp3", durationMs: 300_000))

        // Track >= 10 min saves in middle, clears near start/end (<30s)
        let longDur: Int64 = 900_000
        store.saveResumePosition(songPath: "mix.mp3", durationMs: longDur, positionMs: 400_000)
        XCTAssertEqual(store.resumePosition(for: "mix.mp3", durationMs: longDur), 400_000)

        store.saveResumePosition(songPath: "mix.mp3", durationMs: longDur, positionMs: 15_000)
        XCTAssertNil(store.resumePosition(for: "mix.mp3", durationMs: longDur))

        // Bookmarks dedup within 1000ms
        XCTAssertTrue(store.addBookmark(songPath: "mix.mp3", positionMs: 60_000))
        XCTAssertFalse(store.addBookmark(songPath: "mix.mp3", positionMs: 60_500))
        XCTAssertTrue(store.addBookmark(songPath: "mix.mp3", positionMs: 62_000))
        XCTAssertEqual(store.bookmarks(for: "mix.mp3").count, 2)
    }

    // MARK: - ShuffleHelper

    func testShuffleHelperPinsCurrentSongAtZero() {
        let items = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
        let shuffled = ShuffleHelper.makeShuffleList(items, currentIndex: 4)
        XCTAssertEqual(shuffled.first, 4)
        XCTAssertEqual(Set(shuffled), Set(items))
    }

    // MARK: - SQLite Database (Playlists, Blacklist Collapse, History)

    func testDatabasePlaylistsAndBlacklistCollapse() {
        let db = MetroDatabase(inMemory: true)
        let pid = db.createPlaylist(name: "Chill", songIds: ["s1", "s2"])
        XCTAssertGreaterThan(pid, 0)
        let lists = db.fetchPlaylists()
        XCTAssertEqual(lists.count, 1)
        XCTAssertEqual(lists[0].songIds, ["s1", "s2"])

        db.addBlacklistPath("Music/Sub/Deep")
        db.addBlacklistPath("Music")
        // Adding parent supersedes child
        XCTAssertEqual(db.fetchBlacklistPaths(), ["Music"])
        // Adding child under already blacklisted parent is ignored
        db.addBlacklistPath("Music/Other")
        XCTAssertEqual(db.fetchBlacklistPaths(), ["Music"])
    }

    // MARK: - WCAG Contrast & Color Desaturation

    func testWCAGContrastAdjustment() {
        let bg = UIColor(hex: 0x202124)
        let darkFg = UIColor(hex: 0x333333)
        let adjusted = darkFg.adjustedForContrast(against: bg, minContrast: 4.5)
        XCTAssertGreaterThanOrEqual(UIColor.contrastRatio(adjusted, bg), 4.5)
    }

    // MARK: - Localization Completeness (Zero Raw Keys)

    func testSettingsAndCoreKeysAreLocalizedInEnglishAndVietnamese() {
        let keysToVerify = [
            "close", "cancel", "look_and_feel", "look_and_feel_summary",
            "personalize_summary", "images", "images_summary", "audio", "audio_summary",
            "others_summary", "welcome_itunes_title", "welcome_documents_title",
            "spotify", "youtube_music", "playing_queue", "history_label"
        ]
        for lang in ["en", "vi"] {
            LocalizationManager.shared.languageCode = lang
            for key in keysToVerify {
                let resolved = LocalizationManager.shared.string(key)
                XCTAssertNotEqual(resolved, key, "Missing '\(key)' in '\(lang)' localization")
                XCTAssertFalse(resolved.isEmpty, "Empty '\(key)' in '\(lang)' localization")
            }
        }
        LocalizationManager.shared.languageCode = "auto"
    }
}
