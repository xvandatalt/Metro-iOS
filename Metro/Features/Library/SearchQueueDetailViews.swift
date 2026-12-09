import SwiftUI

// MARK: - Search Tab (`SearchFragment.kt` + 6 Filter Chips + Vietnamese Accent-Insensitive Engine)

struct SearchView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let menuActions: SongMenuActions
    let onSelectAlbum: (Album) -> Void
    let onSelectArtist: (Artist) -> Void
    let onSelectPlaylist: (MetroPlaylist) -> Void
    let onSelectGenre: (Genre) -> Void
    var onDismiss: (() -> Void)? = nil

    @State private var query: String = ""
    @State private var filter: SearchFilter = .all

    private var matchedSongs: [Song] {
        guard filter == .all || filter == .songs, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return library.songs.filter {
            VietnameseSearchEngine.matches(candidate: $0.title, query: query) ||
            VietnameseSearchEngine.matches(candidate: $0.artistName, query: query) ||
            VietnameseSearchEngine.matches(candidate: $0.albumName, query: query)
        }
    }

    private var matchedArtists: [Artist] {
        guard filter == .all || filter == .artists || filter == .albumArtists, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return library.artists.filter { VietnameseSearchEngine.matches(candidate: $0.name, query: query) }
    }

    private var matchedAlbums: [Album] {
        guard filter == .all || filter == .albums, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return library.albums.filter {
            VietnameseSearchEngine.matches(candidate: $0.title, query: query) ||
            VietnameseSearchEngine.matches(candidate: $0.artistName, query: query)
        }
    }

    private var matchedGenres: [Genre] {
        guard filter == .all || filter == .genres, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return library.genres.filter { VietnameseSearchEngine.matches(candidate: $0.name, query: query) }
    }

    private var matchedPlaylists: [MetroPlaylist] {
        guard filter == .all || filter == .playlists, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return library.playlists.filter { VietnameseSearchEngine.matches(candidate: $0.name, query: query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Search Input Bar
            HStack(spacing: 10) {
                if let dismiss = onDismiss {
                    Button(action: dismiss) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                }

                TextField(l10n.string("search_hint", fallback: l10n.string("action_search")), text: $query)
                    .font(CustomFontManager.shared.font(size: 16))
                    .foregroundColor(theme.textPrimary)
                    .disableAutocorrection(true)

                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 52)
            .background(theme.cardSurface)

            // 6 Horizontal Filter Chips (`SearchChipStyle`: checked fill accent @ 50%)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    searchChip(.songs, label: l10n.string("songs"))
                    searchChip(.artists, label: l10n.string("artists"))
                    searchChip(.albums, label: l10n.string("albums"))
                    searchChip(.albumArtists, label: l10n.string("album_artist"))
                    searchChip(.genres, label: l10n.string("genres"))
                    searchChip(.playlists, label: l10n.string("playlists"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundColor(theme.textSecondary.opacity(0.6))
                    Text(l10n.string("action_search"))
                        .font(CustomFontManager.shared.font(size: 16, weight: .medium))
                        .foregroundColor(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if !matchedSongs.isEmpty {
                            sectionOverline(l10n.string("songs"))
                            ForEach(matchedSongs) { song in
                                SongRowView(
                                    song: song,
                                    theme: theme,
                                    isPlaying: playback.currentSong?.id == song.id,
                                    onTap: {
                                        playback.playNext([song])
                                        playback.playNextTrack()
                                    },
                                    menuActions: menuActions
                                )
                            }
                        }

                        if !matchedAlbums.isEmpty {
                            sectionOverline(l10n.string("albums"))
                            ForEach(matchedAlbums) { album in
                                Button {
                                    onSelectAlbum(album)
                                    onDismiss?()
                                } label: {
                                    bigSearchRow(song: album.representativeSong, title: album.title, subtitle: album.artistName)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !matchedArtists.isEmpty {
                            sectionOverline(l10n.string("artists"))
                            ForEach(matchedArtists) { artist in
                                Button {
                                    onSelectArtist(artist)
                                    onDismiss?()
                                } label: {
                                    bigSearchRow(song: artist.representativeSong, title: artist.name, subtitle: "\(artist.songCount) \(l10n.string("songs").lowercased())")
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !matchedGenres.isEmpty {
                            sectionOverline(l10n.string("genres"))
                            ForEach(matchedGenres) { genre in
                                Button {
                                    onSelectGenre(genre)
                                    onDismiss?()
                                } label: {
                                    bigSearchRow(song: genre.representativeSong, title: genre.name, subtitle: "\(genre.songCount) \(l10n.string("songs").lowercased())")
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !matchedPlaylists.isEmpty {
                            sectionOverline(l10n.string("playlists"))
                            ForEach(matchedPlaylists) { pl in
                                Button {
                                    onSelectPlaylist(pl)
                                    onDismiss?()
                                } label: {
                                    bigSearchRow(song: library.songs(in: pl).first, title: pl.name, subtitle: "\(pl.songIds.count) \(l10n.string("songs").lowercased())")
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if matchedSongs.isEmpty && matchedAlbums.isEmpty && matchedArtists.isEmpty && matchedGenres.isEmpty && matchedPlaylists.isEmpty {
                            Text(l10n.string("no_results"))
                                .font(CustomFontManager.shared.font(size: 16))
                                .foregroundColor(theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 48)
                        }
                    }
                    .padding(.bottom, 40)
                }
            }
        }
        .background(theme.surface.ignoresSafeArea())
    }

    private func searchChip(_ target: SearchFilter, label: String) -> some View {
        let selected = (filter == target)
        return Button {
            filter = selected ? .all : target
        } label: {
            Text(label)
                .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                .foregroundColor(selected ? theme.onAccent : theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(selected ? theme.accent.opacity(0.65) : theme.cardSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func sectionOverline(_ text: String) -> some View {
        Text(text.uppercased())
            .font(CustomFontManager.shared.font(size: 12, weight: .bold))
            .foregroundColor(theme.accent)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }

    private func bigSearchRow(song: Song?, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            SongArtworkView(song: song, cornerRadius: 6, size: CGSize(width: 120, height: 120))
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(CustomFontManager.shared.font(size: 15, weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(CustomFontManager.shared.font(size: 13))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

// MARK: - Playing Queue (`PlayingQueueFragment.kt`)

struct QueueView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors
    @State private var editMode: EditMode = .active

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button { presentationMode.wrappedValue.dismiss() } label: {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.string("playing_queue"))
                            .font(CustomFontManager.shared.font(size: 19, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                        Text("\(l10n.string("up_next")) • \(TimeFormatter.formatTotalDuration(playback.remainingQueueDurationMs))")
                            .font(CustomFontManager.shared.font(size: 12))
                            .foregroundColor(theme.textSecondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 8)
                .frame(height: 58)
                .background(theme.surface)

                List {
                    ForEach(Array(playback.playingQueue.enumerated()), id: \.offset) { idx, song in
                        HStack(spacing: 12) {
                            SongArtworkView(song: song, cornerRadius: 4, size: CGSize(width: 100, height: 100))
                                .frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(CustomFontManager.shared.font(size: 14, weight: idx == playback.currentIndex ? .bold : .medium))
                                    .foregroundColor(idx == playback.currentIndex ? theme.accent : theme.textPrimary)
                                    .lineLimit(1)
                                Text(song.artistName)
                                    .font(CustomFontManager.shared.font(size: 12))
                                    .foregroundColor(theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .opacity(idx <= playback.currentIndex ? 0.5 : 1.0)
                        .contentShape(Rectangle())
                        .onTapGesture { playback.playSong(at: idx) }
                        .listRowBackground(theme.surface)
                    }
                    .onMove { src, dst in playback.moveSong(from: src, to: dst) }
                    .onDelete { offsets in
                        for idx in offsets.sorted(by: >) {
                            playback.removeSong(at: idx)
                        }
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, $editMode)
            }

            // Clear Queue Extended FAB
            if !playback.playingQueue.isEmpty {
                Button {
                    playback.clearQueue()
                    presentationMode.wrappedValue.dismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                        Text(l10n.string("action_clear_playing_queue"))
                            .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                    }
                    .foregroundColor(theme.onAccent)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(theme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.24), radius: 6, x: 0, y: 3)
                }
                .buttonStyle(.plain)
                .padding(16)
            }
        }
        .background(theme.surface.ignoresSafeArea())
    }
}

// MARK: - DetailListView (History w/ Undo, Last Added, Most Played, Favorites, Top/Recent Artists & Albums)

struct DetailListView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let type: DetailListType
    let theme: MetroThemeColors
    let menuActions: SongMenuActions
    let onSelectAlbum: (Album) -> Void
    let onSelectArtist: (Artist) -> Void
    let onBack: () -> Void

    @State private var clearedHistoryBackup: [(songId: String, timePlayed: TimeInterval)]?

    private var title: String {
        switch type {
        case .history: return l10n.string("history_label")
        case .lastAdded: return l10n.string("last_added")
        case .topPlayed: return l10n.string("my_top_tracks")
        case .topArtists: return l10n.string("top_artists")
        case .recentArtists: return l10n.string("recent_artists")
        case .topAlbums: return l10n.string("top_albums")
        case .recentAlbums: return l10n.string("recent_albums")
        case .favorites: return l10n.string("favorites")
        }
    }

    private var listSongs: [Song] {
        switch type {
        case .history: return library.historySongs()
        case .lastAdded: return library.lastAddedSongs()
        case .topPlayed: return library.topPlayedSongs()
        case .favorites: return library.favoriteSongs()
        default: return []
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                Text(title)
                    .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                    .foregroundColor(theme.textPrimary)
                Spacer()
                if type == .history {
                    Button(l10n.string("clear_history")) {
                        clearedHistoryBackup = MetroDatabase.shared.fetchHistory()
                        MetroDatabase.shared.clearHistory()
                        library.refreshSuggestionsAndHome()
                    }
                    .font(CustomFontManager.shared.font(size: 13, weight: .semibold))
                    .foregroundColor(theme.accent)
                    .padding(.trailing, 12)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 52)

            // Undo banner after clearing history
            if let backup = clearedHistoryBackup {
                HStack {
                    Text(l10n.string("history_cleared"))
                        .font(CustomFontManager.shared.font(size: 13))
                        .foregroundColor(theme.textPrimary)
                    Spacer()
                    Button(l10n.string("action_undo", fallback: "Undo")) {
                        MetroDatabase.shared.restoreHistory(backup)
                        clearedHistoryBackup = nil
                        library.refreshSuggestionsAndHome()
                    }
                    .font(CustomFontManager.shared.font(size: 13, weight: .bold))
                    .foregroundColor(theme.accent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(theme.elevatedAccentSurface)
            }

            switch type {
            case .history, .lastAdded, .topPlayed, .favorites:
                let songs = listSongs
                ScrollView {
                    VStack(spacing: 0) {
                        if !songs.isEmpty {
                            // `item_list_quick_actions.xml`: side-by-side Outlined Play all + Filled Shuffle
                            HStack(spacing: 12) {
                                MetroOutlinedActionButton(title: l10n.string("action_play"), iconName: "play.fill", accentColor: theme.accent, isGranted: false) {
                                    playback.openQueue(songs, startIndex: 0, autoPlay: true)
                                }
                                MetroFilledButton(title: l10n.string("action_shuffle_all"), backgroundColor: theme.accent, foregroundColor: theme.onAccent) {
                                    playback.openAndShuffleQueue(songs)
                                }
                            }
                            .padding(16)
                        }

                        LazyVStack(spacing: 0) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { idx, song in
                                SongRowView(
                                    song: song,
                                    theme: theme,
                                    isPlaying: playback.currentSong?.id == song.id,
                                    onTap: { playback.openQueue(songs, startIndex: idx, autoPlay: true) },
                                    menuActions: menuActions
                                )
                            }
                        }
                    }
                }
            case .topArtists, .recentArtists:
                let list = library.homeSections.first(where: {
                    ($0.kind == .topArtists && type == .topArtists) || ($0.kind == .recentArtists && type == .recentArtists)
                })?.artists ?? library.artists
                let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(list) { artist in
                            MetroGridCard(song: artist.representativeSong, title: artist.name, subtitle: "\(artist.songCount)", style: .circular, theme: theme)
                                .onTapGesture { onSelectArtist(artist) }
                        }
                    }
                    .padding(14)
                }
            case .topAlbums, .recentAlbums:
                let list = library.homeSections.first(where: {
                    ($0.kind == .topAlbums && type == .topAlbums) || ($0.kind == .recentAlbums && type == .recentAlbums)
                })?.albums ?? library.albums
                let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(list) { album in
                            MetroGridCard(song: album.representativeSong, title: album.title, subtitle: album.artistName, style: .grid, theme: theme)
                                .onTapGesture { onSelectAlbum(album) }
                        }
                    }
                    .padding(14)
                }
            }
        }
        .background(theme.surface)
    }
}
