import Foundation
import Combine

@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published private(set) var rawSongs: [Song] = []
    @Published private(set) var songs: [Song] = []
    @Published private(set) var albums: [Album] = []
    @Published private(set) var artists: [Artist] = []
    @Published private(set) var genres: [Genre] = []
    @Published private(set) var playlists: [MetroPlaylist] = []
    @Published private(set) var suggestions: [Song] = []
    @Published private(set) var homeSections: [HomeSection] = []
    @Published private(set) var isScanning: Bool = false
    @Published private(set) var iTunesSongCount: Int = 0
    @Published private(set) var documentsSongCount: Int = 0

    private let prefs = PreferencesStore.shared
    private let db = MetroDatabase.shared
    private let hiddenStore = HiddenSongsStore.shared
    private var cancellables = Set<AnyCancellable>()

    private init() {
        hiddenStore.$hiddenRecords
            .dropFirst()
            .sink { [weak self] _ in self?.rebuildDerivedCollections() }
            .store(in: &cancellables)
    }

    var songsById: [String: Song] {
        Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })
    }

    var favoritesPlaylistName: String {
        L("favorites", fallback: "Favorites")
    }

    func rescan() {
        guard !isScanning else { return }
        isScanning = true

        let includeITunes = prefs.iTunesSourceEnabled
        let includeDocs = prefs.documentsSourceEnabled
        let blacklist = db.fetchBlacklistPaths()
        let minDur = prefs.filterSongSeconds

        DispatchQueue.global(qos: .userInitiated).async {
            let scanned = LibraryScanner.shared.scanAll(
                includeITunes: includeITunes,
                includeDocuments: includeDocs,
                blacklistPaths: blacklist,
                minDurationSec: minDur
            )
            let itCount = scanned.filter { $0.source == .iTunes }.count
            let docCount = scanned.filter { $0.source == .sandbox }.count

            DispatchQueue.main.async {
                self.rawSongs = scanned
                self.iTunesSongCount = itCount
                self.documentsSongCount = docCount
                self.rebuildDerivedCollections()
                self.isScanning = false
            }
        }
    }

    func rebuildDerivedCollections() {
        let hiddenIds = hiddenStore.hiddenSongIds
        let visible = rawSongs.filter { !hiddenIds.contains($0.id) }
        songs = sortSongs(visible, order: prefs.songSortOrder)

        // Group Albums
        let albumGroups = Dictionary(grouping: visible, by: \.albumId)
        let builtAlbums = albumGroups.map { (id, list) in
            let sorted = sortDetailSongs(list, order: .trackNumber)
            return Album(id: id, songs: sorted)
        }
        albums = sortAlbums(builtAlbums, order: prefs.albumSortOrder)

        // Group Artists (or Album Artists)
        let useAlbumArtists = prefs.albumArtistsOnly
        var artistAlbumMap: [String: (name: String, albums: [Album])] = [:]
        for album in builtAlbums {
            let key: String
            let displayName: String
            if useAlbumArtists {
                let aa = album.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)
                if aa.isEmpty { continue }
                key = "aa:\(aa.lowercased())"
                displayName = aa
            } else {
                key = album.artistId
                displayName = album.artistName
            }
            var entry = artistAlbumMap[key] ?? (displayName, [])
            entry.albums.append(album)
            artistAlbumMap[key] = entry
        }
        let builtArtists = artistAlbumMap.map { (k, v) in
            Artist(id: k, name: v.name, albums: v.albums, isAlbumArtist: useAlbumArtists)
        }
        artists = sortArtists(builtArtists, order: prefs.artistSortOrder)

        // Group Genres
        let genreGroups = Dictionary(grouping: visible.filter { !$0.genreName.isEmpty }, by: { $0.genreName.lowercased() })
        genres = genreGroups.compactMap { (_, list) -> Genre? in
            guard let name = list.first?.genreName, !list.isEmpty else { return nil }
            return Genre(id: "genre:\(name.lowercased())", name: name, songs: list)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        // Playlists
        let allPlaylists = db.fetchPlaylists().map { pl -> MetroPlaylist in
            MetroPlaylist(id: pl.id, name: pl.name, songIds: pl.songIds.filter { !hiddenIds.contains($0) })
        }
        playlists = sortPlaylists(allPlaylists, order: prefs.playlistSortOrder)

        refreshSuggestionsAndHome()
    }

    func refreshSuggestionsAndHome() {
        let map = songsById
        let historyRows = db.fetchHistory()
        let historyIds = Set(historyRows.map(\.songId))
        let cutoff = prefs.recentlyPlayedInterval.cutoffDate().timeIntervalSince1970

        var notPlayed = songs.filter { !historyIds.contains($0.id) }
        let oldHistory = historyRows
            .filter { $0.timePlayed < cutoff }
            .sorted { $0.timePlayed < $1.timePlayed }
            .compactMap { map[$0.songId] }
        notPlayed.append(contentsOf: oldHistory)

        if prefs.showHomeSuggestions && notPlayed.count > 9 {
            suggestions = Array(notPlayed.shuffled().prefix(16))
        } else {
            suggestions = []
        }

        var sections: [HomeSection] = []
        let topSongs = topPlayedSongs()
        let recentSongs = lastAddedSongs()

        let topArtistsList = Array(artistsFromSongs(topSongs).prefix(5))
        if !topArtistsList.isEmpty {
            sections.append(HomeSection(kind: .topArtists, titleKey: "top_artists", artists: topArtistsList, albums: [], songs: []))
        }

        let topAlbumsList = Array(albumsFromSongs(topSongs).prefix(5))
        if !topAlbumsList.isEmpty {
            sections.append(HomeSection(kind: .topAlbums, titleKey: "top_albums", artists: [], albums: topAlbumsList, songs: []))
        }

        let recentArtistsList = Array(artistsFromSongs(recentSongs).prefix(5))
        if !recentArtistsList.isEmpty {
            sections.append(HomeSection(kind: .recentArtists, titleKey: "recent_artists", artists: recentArtistsList, albums: [], songs: []))
        }

        let recentAlbumsList = Array(albumsFromSongs(recentSongs).prefix(5))
        if !recentAlbumsList.isEmpty {
            sections.append(HomeSection(kind: .recentAlbums, titleKey: "recent_albums", artists: [], albums: recentAlbumsList, songs: []))
        }

        let favs = favoriteSongs()
        if !favs.isEmpty {
            sections.append(HomeSection(kind: .favorites, titleKey: "favorites", artists: [], albums: [], songs: favs))
        }

        homeSections = sections
    }

    // MARK: - Smart Lists

    func historySongs() -> [Song] {
        let map = songsById
        return db.fetchHistory().compactMap { map[$0.songId] }
    }

    func lastAddedSongs() -> [Song] {
        let cutoff = prefs.lastAddedInterval.cutoffDate().timeIntervalSince1970
        return songs
            .filter { $0.dateAdded >= cutoff }
            .sorted { $0.dateAdded > $1.dateAdded }
    }

    func topPlayedSongs() -> [Song] {
        let map = songsById
        return db.fetchPlayCounts(limit: 99).compactMap { map[$0.songId] }
    }

    func favoriteSongs() -> [Song] {
        let map = songsById
        guard let fav = playlists.first(where: { $0.name == favoritesPlaylistName || $0.name == "Favorites" || $0.name == "Yêu thích" }) else {
            return []
        }
        return fav.songIds.compactMap { map[$0] }
    }

    func isFavorite(_ song: Song) -> Bool {
        favoriteSongs().contains { $0.id == song.id }
    }

    func toggleFavorite(_ song: Song) {
        let favName = favoritesPlaylistName
        if let existing = playlists.first(where: { $0.name == favName || $0.name == "Favorites" || $0.name == "Yêu thích" }) {
            if existing.songIds.contains(song.id) {
                db.removeSong(song.id, fromPlaylist: existing.id)
            } else {
                db.addSongs([song.id], toPlaylist: existing.id)
            }
        } else {
            db.createPlaylist(name: favName, songIds: [song.id])
        }
        rebuildDerivedCollections()
    }

    func songs(in playlist: MetroPlaylist) -> [Song] {
        let map = songsById
        return playlist.songIds.compactMap { map[$0] }
    }

    // MARK: - Mutations

    func createPlaylist(name: String, songs initialSongs: [Song] = []) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        db.createPlaylist(name: trimmed, songIds: initialSongs.map(\.id))
        rebuildDerivedCollections()
    }

    func renamePlaylist(_ playlist: MetroPlaylist, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        db.renamePlaylist(id: playlist.id, newName: trimmed)
        rebuildDerivedCollections()
    }

    func deletePlaylist(_ playlist: MetroPlaylist) {
        db.deletePlaylist(id: playlist.id)
        rebuildDerivedCollections()
    }

    func addSongs(_ songsToAdd: [Song], to playlist: MetroPlaylist) {
        db.addSongs(songsToAdd.map(\.id), toPlaylist: playlist.id)
        rebuildDerivedCollections()
    }

    func removeSong(_ song: Song, from playlist: MetroPlaylist) {
        db.removeSong(song.id, fromPlaylist: playlist.id)
        rebuildDerivedCollections()
    }

    func reorderPlaylist(_ playlist: MetroPlaylist, newSongIds: [String]) {
        db.replacePlaylistSongs(playlistId: playlist.id, orderedSongIds: newSongIds)
        rebuildDerivedCollections()
    }

    func hideSong(_ song: Song) {
        hiddenStore.hide(song)
        rebuildDerivedCollections()
    }

    func deleteSandboxSong(_ song: Song) -> Bool {
        guard song.source == .sandbox, let url = song.fileURL else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            rawSongs.removeAll { $0.id == song.id }
            rebuildDerivedCollections()
            return true
        } catch {
            return false
        }
    }

    // MARK: - Greeting (Exact Android hours: 5..11 morning, 12..17 afternoon, 18..4 evening)

    func greetingKey(for date: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5...11: return "good_morning"
        case 12...17: return "good_afternoon"
        default: return "good_evening"
        }
    }

    // MARK: - Sorting Helpers

    func sortSongs(_ list: [Song], order: SongSortOrder) -> [Song] {
        switch order {
        case .defaultOrder: return list
        case .aToZ: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .zToA: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedDescending }
        case .artist: return list.sorted { $0.artistName.localizedStandardCompare($1.artistName) == .orderedAscending }
        case .albumArtist: return list.sorted { $0.albumArtist.localizedStandardCompare($1.albumArtist) == .orderedAscending }
        case .album: return list.sorted { $0.albumName.localizedStandardCompare($1.albumName) == .orderedAscending }
        case .year: return list.sorted { $0.year > $1.year }
        case .duration: return list.sorted { $0.durationMs > $1.durationMs }
        case .dateAdded: return list.sorted { $0.dateAdded > $1.dateAdded }
        case .dateModified: return list.sorted { $0.dateModified > $1.dateModified }
        case .composer: return list.sorted { $0.composer.localizedStandardCompare($1.composer) == .orderedAscending }
        }
    }

    func sortAlbums(_ list: [Album], order: AlbumSortOrder) -> [Album] {
        switch order {
        case .aToZ: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .zToA: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedDescending }
        case .artist: return list.sorted { $0.albumArtist.localizedStandardCompare($1.albumArtist) == .orderedAscending }
        case .year: return list.sorted { $0.year > $1.year }
        case .numberOfSongs: return list.sorted { $0.songCount > $1.songCount }
        }
    }

    func sortArtists(_ list: [Artist], order: ArtistSortOrder) -> [Artist] {
        switch order {
        case .aToZ: return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .zToA: return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedDescending }
        }
    }

    func sortPlaylists(_ list: [MetroPlaylist], order: PlaylistSortOrder) -> [MetroPlaylist] {
        switch order {
        case .aToZ: return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .zToA: return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedDescending }
        case .songCountAsc: return list.sorted { $0.songIds.count < $1.songIds.count }
        case .songCountDesc: return list.sorted { $0.songIds.count > $1.songIds.count }
        }
    }

    func sortDetailSongs(_ list: [Song], order: DetailSongSortOrder) -> [Song] {
        switch order {
        case .trackNumber:
            return list.sorted {
                if $0.discNumber != $1.discNumber { return $0.discNumber < $1.discNumber }
                if $0.trackNumber != $1.trackNumber { return $0.trackNumber < $1.trackNumber }
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        case .aToZ: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .zToA: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedDescending }
        case .album: return list.sorted { $0.albumName.localizedStandardCompare($1.albumName) == .orderedAscending }
        case .year: return list.sorted { $0.year > $1.year }
        case .duration: return list.sorted { $0.durationMs < $1.durationMs }
        }
    }

    private func albumsFromSongs(_ source: [Song]) -> [Album] {
        let map = Dictionary(uniqueKeysWithValues: albums.map { ($0.id, $0) })
        var seen = Set<String>()
        var result: [Album] = []
        for s in source {
            if !seen.contains(s.albumId), let alb = map[s.albumId] {
                seen.insert(s.albumId)
                result.append(alb)
            }
        }
        return result
    }

    private func artistsFromSongs(_ source: [Song]) -> [Artist] {
        let map = Dictionary(uniqueKeysWithValues: artists.map { ($0.id, $0) })
        var seen = Set<String>()
        var result: [Artist] = []
        for s in source {
            if !seen.contains(s.artistId), let art = map[s.artistId] {
                seen.insert(s.artistId)
                result.append(art)
            }
        }
        return result
    }
}
