import SwiftUI

// MARK: - Songs Tab (`SongsFragment.kt`)

struct SongsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let menuActions: SongMenuActions

    @State private var selectedIds = Set<String>()
    private var isMultiSelecting: Bool { !selectedIds.isEmpty }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if isMultiSelecting {
                    MultiSelectCABBar(
                        selectedCount: selectedIds.count,
                        theme: theme,
                        onClose: { selectedIds.removeAll() },
                        onSelectAll: { selectedIds = Set(library.songs.map(\.id)) },
                        onPlayNext: {
                            let picked = library.songs.filter { selectedIds.contains($0.id) }
                            playback.playNext(picked)
                            selectedIds.removeAll()
                        },
                        onEnqueue: {
                            let picked = library.songs.filter { selectedIds.contains($0.id) }
                            playback.enqueue(picked)
                            selectedIds.removeAll()
                        },
                        onAddToPlaylist: {
                            let picked = library.songs.filter { selectedIds.contains($0.id) }
                            menuActions.onAddToPlaylist(picked)
                            selectedIds.removeAll()
                        }
                    )
                }

                if library.songs.isEmpty {
                    emptyLibraryPlaceholder
                } else if prefs.songGridSize <= 1 {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(library.songs.enumerated()), id: \.element.id) { idx, song in
                                SongRowView(
                                    song: song,
                                    theme: theme,
                                    isPlaying: playback.currentSong?.id == song.id,
                                    isSelected: selectedIds.contains(song.id),
                                    onTap: {
                                        if isMultiSelecting {
                                            toggleSelection(song.id)
                                        } else {
                                            playback.openQueue(library.songs, startIndex: idx, autoPlay: true)
                                        }
                                    },
                                    onLongPress: { toggleSelection(song.id) },
                                    menuActions: menuActions
                                )
                            }
                            Spacer(minLength: 88)
                        }
                    }
                } else {
                    let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: max(2, min(4, prefs.songGridSize)))
                    ScrollView {
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(Array(library.songs.enumerated()), id: \.element.id) { idx, song in
                                MetroGridCard(
                                    song: song,
                                    title: song.title,
                                    subtitle: song.artistName,
                                    style: prefs.songGridStyle,
                                    theme: theme,
                                    isSelected: selectedIds.contains(song.id)
                                )
                                .onTapGesture {
                                    if isMultiSelecting {
                                        toggleSelection(song.id)
                                    } else {
                                        playback.openQueue(library.songs, startIndex: idx, autoPlay: true)
                                    }
                                }
                                .onLongPressGesture { toggleSelection(song.id) }
                            }
                        }
                        .padding(12)
                        .padding(.bottom, 80)
                    }
                }
            }

            if !library.songs.isEmpty && !isMultiSelecting {
                ShuffleFABOverlay(theme: theme) {
                    playback.openAndShuffleQueue(library.songs)
                }
            }
        }
        .background(theme.surface)
    }

    private func toggleSelection(_ id: String) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    private var emptyLibraryPlaceholder: some View {
        VStack(spacing: 12) {
            Text("¯\\_(ツ)_/¯")
                .font(CustomFontManager.shared.font(size: 30))
                .foregroundColor(theme.textSecondary)
            Text(l10n.string("empty"))
                .font(CustomFontManager.shared.font(size: 18, weight: .semibold))
                .foregroundColor(theme.textPrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Albums Tab (`AlbumsFragment.kt`) & Album Details (`AlbumDetailsFragment.kt`)

struct AlbumsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let onSelectAlbum: (Album) -> Void

    var body: some View {
        ZStack {
            if library.albums.isEmpty {
                Text(l10n.string("empty"))
                    .font(CustomFontManager.shared.font(size: 18, weight: .semibold))
                    .foregroundColor(theme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: max(1, min(4, prefs.albumGridSize)))
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(library.albums) { album in
                            MetroGridCard(
                                song: album.representativeSong,
                                title: album.title,
                                subtitle: album.artistName,
                                style: prefs.albumGridStyle,
                                theme: theme
                            )
                            .onTapGesture { onSelectAlbum(album) }
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 80)
                }
            }

            if !library.albums.isEmpty {
                ShuffleFABOverlay(theme: theme) {
                    let flattened = library.albums.shuffled().flatMap(\.songs)
                    playback.openQueue(flattened, startIndex: 0, autoPlay: true)
                }
            }
        }
        .background(theme.surface)
    }
}

struct AlbumDetailsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let album: Album
    let theme: MetroThemeColors
    let menuActions: SongMenuActions
    let onSelectArtist: (Artist) -> Void
    let onSelectAlbum: (Album) -> Void
    let onBack: () -> Void

    @State private var palette: ArtworkPalette?

    private var sortedSongs: [Song] {
        library.sortDetailSongs(album.songs, order: prefs.albumDetailSongSortOrder)
    }

    private var moreAlbumsByArtist: [Album] {
        library.albums.filter { $0.artistName == album.artistName && $0.id != album.id }
    }

    private var accentBtnColor: Color {
        if let p = palette, p != .fallback {
            return Color(p.actionBarColor.adjustedForContrast(against: theme.surfaceUIColor, minContrast: 3.0))
        }
        return theme.accent
    }

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)

                Spacer()

                Menu {
                    Picker(l10n.string("sort_order"), selection: $prefs.albumDetailSongSortOrder) {
                        Text(l10n.string("sort_order_track_list")).tag(DetailSongSortOrder.trackNumber)
                        Text(l10n.string("sort_order_a_z")).tag(DetailSongSortOrder.aToZ)
                        Text(l10n.string("sort_order_z_a")).tag(DetailSongSortOrder.zToA)
                        Text(l10n.string("sort_order_duration")).tag(DetailSongSortOrder.duration)
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 18))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }

                Menu {
                    Button { playback.playNext(sortedSongs) } label: { Label(l10n.string("action_play_next"), systemImage: "text.insert") }
                    Button { playback.enqueue(sortedSongs) } label: { Label(l10n.string("action_add_to_playing_queue"), systemImage: "text.append") }
                    Button { menuActions.onAddToPlaylist(sortedSongs) } label: { Label(l10n.string("action_add_to_playlist"), systemImage: "text.badge.plus") }
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 18))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 50)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Hero Art: 1:1 rounded 40pt (`m3_card_large_radius`)
                    SongArtworkView(song: album.representativeSong, cornerRadius: 40, size: CGSize(width: 640, height: 640))
                        .aspectRatio(1, contentMode: .fit)
                        .padding(.horizontal, 16)
                        .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 6)

                    // Metadata Row (`52pt` circular artist avatar + bold title + caption)
                    HStack(spacing: 14) {
                        SongArtworkView(song: album.representativeSong, cornerRadius: 26, size: CGSize(width: 120, height: 120))
                            .frame(width: 52, height: 52)
                            .onTapGesture {
                                if let art = library.artists.first(where: { $0.name == album.artistName }) {
                                    onSelectArtist(art)
                                }
                            }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(album.title)
                                .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(2)
                            let yearPart = album.year > 0 ? " • \(album.year)" : ""
                            Text("\(album.artistName)\(yearPart) • \(TimeFormatter.formatTotalDuration(album.totalDurationMs))")
                                .font(CustomFontManager.shared.font(size: 12))
                                .foregroundColor(theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                    // Equal-width Play All (outlined) + Shuffle (filled) tinted by palette
                    HStack(spacing: 12) {
                        MetroOutlinedActionButton(
                            title: l10n.string("action_play"),
                            iconName: "play.fill",
                            accentColor: accentBtnColor,
                            isGranted: false
                        ) {
                            playback.openQueue(sortedSongs, startIndex: 0, autoPlay: true)
                        }

                        MetroFilledButton(
                            title: l10n.string("action_shuffle_all"),
                            backgroundColor: accentBtnColor,
                            foregroundColor: .white
                        ) {
                            playback.openAndShuffleQueue(sortedSongs)
                        }
                    }
                    .padding(.horizontal, 16)

                    // Tracklist header
                    Text("\(sortedSongs.count) \(l10n.string("songs").lowercased())")
                        .font(CustomFontManager.shared.font(size: 18, weight: .bold))
                        .foregroundColor(theme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

                    LazyVStack(spacing: 0) {
                        ForEach(Array(sortedSongs.enumerated()), id: \.element.id) { idx, song in
                            let trk = song.trackNumber > 0 ? "\(song.trackNumber) | " : ""
                            SongRowView(
                                song: song,
                                theme: theme,
                                isPlaying: playback.currentSong?.id == song.id,
                                trailingTrackInfo: "\(trk)\(TimeFormatter.formatMs(song.durationMs))",
                                onTap: { playback.openQueue(sortedSongs, startIndex: idx, autoPlay: true) },
                                menuActions: menuActions
                            )
                        }
                    }

                    // More from Artist
                    if !moreAlbumsByArtist.isEmpty {
                        Text("\(l10n.string("more_from", fallback: "More from")) \(album.artistName)")
                            .font(CustomFontManager.shared.font(size: 18, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                            .padding(.horizontal, 16)
                            .padding(.top, 8)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 14) {
                                ForEach(moreAlbumsByArtist) { other in
                                    VStack(alignment: .leading, spacing: 6) {
                                        SongArtworkView(song: other.representativeSong, cornerRadius: 16, size: CGSize(width: 220, height: 220))
                                            .frame(width: 140, height: 140)
                                        Text(other.title)
                                            .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                                            .foregroundColor(theme.textPrimary)
                                            .lineLimit(1)
                                            .frame(width: 140, alignment: .leading)
                                    }
                                    .onTapGesture { onSelectAlbum(other) }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    Spacer(minLength: 32)
                }
            }
        }
        .background(theme.surface)
        .onAppear {
            if let song = album.representativeSong {
                DispatchQueue.global(qos: .userInitiated).async {
                    let img = ArtworkPaletteExtractor.shared.artwork(for: song, targetSize: CGSize(width: 180, height: 180))
                    let p = ArtworkPaletteExtractor.shared.extractPalette(from: img, cacheKey: song.id)
                    DispatchQueue.main.async { self.palette = p }
                }
            }
        }
    }
}

// MARK: - Artists Tab (`ArtistsFragment.kt`) & Artist Details (`AbsArtistDetailsFragment.kt`)

struct ArtistsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let onSelectArtist: (Artist) -> Void

    var body: some View {
        ZStack {
            if library.artists.isEmpty {
                Text(l10n.string("empty"))
                    .font(CustomFontManager.shared.font(size: 18, weight: .semibold))
                    .foregroundColor(theme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: max(1, min(4, prefs.artistGridSize)))
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(library.artists) { artist in
                            MetroGridCard(
                                song: artist.representativeSong,
                                title: artist.name,
                                subtitle: "\(artist.albumCount) \(l10n.string("albums").lowercased()) • \(artist.songCount)",
                                style: prefs.artistGridStyle,
                                theme: theme
                            )
                            .onTapGesture { onSelectArtist(artist) }
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 80)
                }
            }

            if !library.artists.isEmpty {
                ShuffleFABOverlay(theme: theme) {
                    let flattened = library.artists.shuffled().flatMap(\.songs)
                    playback.openQueue(flattened, startIndex: 0, autoPlay: true)
                }
            }
        }
        .background(theme.surface)
    }
}

struct ArtistDetailsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @ObservedObject private var images = UserImagesStore.shared

    let artist: Artist
    let theme: MetroThemeColors
    let menuActions: SongMenuActions
    let onSelectAlbum: (Album) -> Void
    let onBack: () -> Void

    @State private var pickingArtistPhoto = false

    private var sortedSongs: [Song] {
        library.sortDetailSongs(artist.songs, order: prefs.artistDetailSongSortOrder)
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
                Spacer()
                Menu {
                    Button { playback.playNext(sortedSongs) } label: { Label(l10n.string("action_play_next"), systemImage: "text.insert") }
                    Button { playback.enqueue(sortedSongs) } label: { Label(l10n.string("action_add_to_playing_queue"), systemImage: "text.append") }
                    Button { menuActions.onAddToPlaylist(sortedSongs) } label: { Label(l10n.string("action_add_to_playlist"), systemImage: "text.badge.plus") }
                    Divider()
                    Button { pickingArtistPhoto = true } label: { Label(l10n.string("set_artist_image"), systemImage: "photo") }
                    if images.customArtistImage(for: artist.name) != nil {
                        Button { images.saveCustomArtistImage(nil, for: artist.name) } label: {
                            Label(l10n.string("reset_artist_image"), systemImage: "arrow.uturn.backward")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 18))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 50)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Hero Art 40pt rounded
                    Group {
                        if let custom = images.customArtistImage(for: artist.name) {
                            Image(uiImage: custom)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .aspectRatio(1, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
                        } else {
                            SongArtworkView(song: artist.representativeSong, cornerRadius: 40, size: CGSize(width: 640, height: 640))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .padding(.horizontal, 16)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(artist.name)
                            .font(CustomFontManager.shared.font(size: 22, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                        Text("\(artist.albumCount) \(l10n.string("albums").lowercased()) • \(artist.songCount) \(l10n.string("songs").lowercased()) • \(TimeFormatter.formatTotalDuration(artist.totalDurationMs))")
                            .font(CustomFontManager.shared.font(size: 12))
                            .foregroundColor(theme.textSecondary)
                    }
                    .padding(.horizontal, 16)

                    HStack(spacing: 12) {
                        MetroOutlinedActionButton(title: l10n.string("action_play"), iconName: "play.fill", accentColor: theme.accent, isGranted: false) {
                            playback.openQueue(sortedSongs, startIndex: 0, autoPlay: true)
                        }
                        MetroFilledButton(title: l10n.string("action_shuffle_all"), backgroundColor: theme.accent, foregroundColor: theme.onAccent) {
                            playback.openAndShuffleQueue(sortedSongs)
                        }
                    }
                    .padding(.horizontal, 16)

                    // Albums carousel
                    if !artist.albums.isEmpty {
                        Text(l10n.string("albums"))
                            .font(CustomFontManager.shared.font(size: 18, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                            .padding(.horizontal, 16)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 14) {
                                ForEach(artist.albums) { alb in
                                    VStack(alignment: .leading, spacing: 6) {
                                        SongArtworkView(song: alb.representativeSong, cornerRadius: 16, size: CGSize(width: 220, height: 220))
                                            .frame(width: 140, height: 140)
                                        Text(alb.title)
                                            .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                                            .foregroundColor(theme.textPrimary)
                                            .lineLimit(1)
                                            .frame(width: 140, alignment: .leading)
                                    }
                                    .onTapGesture { onSelectAlbum(alb) }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    // Songs section with inline sort button
                    HStack {
                        Text(l10n.string("songs"))
                            .font(CustomFontManager.shared.font(size: 18, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Menu {
                            Picker(l10n.string("sort_order"), selection: $prefs.artistDetailSongSortOrder) {
                                Text(l10n.string("sort_order_a_z")).tag(DetailSongSortOrder.aToZ)
                                Text(l10n.string("sort_order_z_a")).tag(DetailSongSortOrder.zToA)
                                Text(l10n.string("sort_order_album")).tag(DetailSongSortOrder.album)
                                Text(l10n.string("sort_order_year")).tag(DetailSongSortOrder.year)
                                Text(l10n.string("sort_order_duration")).tag(DetailSongSortOrder.duration)
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 16))
                                .foregroundColor(theme.accent)
                                .padding(8)
                        }
                    }
                    .padding(.horizontal, 16)

                    LazyVStack(spacing: 0) {
                        ForEach(Array(sortedSongs.enumerated()), id: \.element.id) { idx, song in
                            SongRowView(
                                song: song,
                                theme: theme,
                                isPlaying: playback.currentSong?.id == song.id,
                                trailingTrackInfo: TimeFormatter.formatMs(song.durationMs),
                                onTap: { playback.openQueue(sortedSongs, startIndex: idx, autoPlay: true) },
                                menuActions: menuActions
                            )
                        }
                    }

                    Spacer(minLength: 32)
                }
            }
        }
        .background(theme.surface)
        .sheet(isPresented: $pickingArtistPhoto) {
            PhotoPickerView { img in
                if let img = img {
                    images.saveCustomArtistImage(img, for: artist.name)
                }
            }
        }
    }
}
