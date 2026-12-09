import SwiftUI
import UniformTypeIdentifiers
import MediaPlayer

// MARK: - Playlists Tab (`PlaylistsFragment.kt`) & Playlist Details (`PlaylistDetailsFragment.kt`)

struct PlaylistsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let onSelectPlaylist: (MetroPlaylist) -> Void
    let onNewPlaylist: () -> Void
    let onImportPlaylist: () -> Void

    @State private var renamingPlaylist: MetroPlaylist?
    @State private var renameText = ""
    @State private var exportingURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            if library.playlists.isEmpty {
                VStack(spacing: 14) {
                    Text(l10n.string("no_playlists"))
                        .font(CustomFontManager.shared.font(size: 18, weight: .semibold))
                        .foregroundColor(theme.textSecondary)
                    HStack(spacing: 12) {
                        MetroOutlinedActionButton(title: l10n.string("new_playlist_title"), iconName: "plus", accentColor: theme.accent, isGranted: false, action: onNewPlaylist)
                        MetroOutlinedActionButton(title: l10n.string("import_playlist"), iconName: "square.and.arrow.down", accentColor: theme.accent, isGranted: false, action: onImportPlaylist)
                    }
                    .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: max(1, min(3, prefs.playlistGridSize)))
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 16) {
                        ForEach(library.playlists) { playlist in
                            let plSongs = library.songs(in: playlist)
                            VStack(alignment: .leading, spacing: 6) {
                                PlaylistCollageView(songs: plSongs, cornerRadius: 16)
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                                            .foregroundColor(theme.textPrimary)
                                            .lineLimit(1)
                                        Text("\(plSongs.count) \(l10n.string("songs").lowercased())")
                                            .font(CustomFontManager.shared.font(size: 12))
                                            .foregroundColor(theme.textSecondary)
                                    }
                                    Spacer()
                                    Menu {
                                        Button { playback.openQueue(plSongs, startIndex: 0, autoPlay: true) } label: { Label(l10n.string("action_play"), systemImage: "play.fill") }
                                        Button { playback.playNext(plSongs) } label: { Label(l10n.string("action_play_next"), systemImage: "text.insert") }
                                        Button { playback.enqueue(plSongs) } label: { Label(l10n.string("action_add_to_playing_queue"), systemImage: "text.append") }
                                        Divider()
                                        Button {
                                            renamingPlaylist = playlist
                                            renameText = playlist.name
                                        } label: { Label(l10n.string("action_rename"), systemImage: "pencil") }
                                        Button { exportPlaylistM3U(playlist, songs: plSongs) } label: { Label(l10n.string("save_playlist_title"), systemImage: "square.and.arrow.up") }
                                        Button(role: .destructive) { library.deletePlaylist(playlist) } label: { Label(l10n.string("action_delete"), systemImage: "trash") }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .rotationEffect(.degrees(90))
                                            .foregroundColor(theme.textSecondary)
                                            .frame(width: 28, height: 32)
                                    }
                                }
                            }
                            .onTapGesture { onSelectPlaylist(playlist) }
                        }
                    }
                    .padding(14)
                    .padding(.bottom, 72)
                }
            }
        }
        .background(theme.surface)
        .sheet(item: $renamingPlaylist) { pl in
            NavigationView {
                VStack(spacing: 16) {
                    TextField(l10n.string("playlist_name_empty"), text: $renameText)
                        .padding(12)
                        .background(theme.cardSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    MetroFilledButton(title: l10n.string("rename_action"), backgroundColor: theme.accent, foregroundColor: theme.onAccent) {
                        library.renamePlaylist(pl, to: renameText)
                        renamingPlaylist = nil
                    }
                    Spacer()
                }
                .padding(16)
                .background(theme.surface.ignoresSafeArea())
                .navigationTitle(l10n.string("rename_playlist_title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(l10n.string("cancel")) { renamingPlaylist = nil }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { exportingURL != nil }, set: { if !$0 { exportingURL = nil } })) {
            if let url = exportingURL {
                ActivityShareSheet(items: [url])
            }
        }
    }

    private func exportPlaylistM3U(_ playlist: MetroPlaylist, songs: [Song]) {
        let m3u = PlaylistFileImporter.writeM3U(songs: songs)
        let safe = playlist.name.replacingOccurrences(of: "/", with: "_")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).m3u")
        if (try? m3u.write(to: tmp, atomically: true, encoding: .utf8)) != nil {
            exportingURL = tmp
        }
    }
}

struct PlaylistDetailsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let playlistId: Int64
    let theme: MetroThemeColors
    let menuActions: SongMenuActions
    let onBack: () -> Void

    @State private var editMode: EditMode = .inactive

    private var playlist: MetroPlaylist? {
        library.playlists.first { $0.id == playlistId }
    }

    private var songs: [Song] {
        guard let pl = playlist else { return [] }
        return library.songs(in: pl)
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
                Button {
                    editMode = (editMode == .active) ? .inactive : .active
                } label: {
                    Text(editMode == .active ? l10n.string("save") : l10n.string("action_edit", fallback: "Reorder"))
                        .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                        .foregroundColor(theme.accent)
                        .padding(.horizontal, 12)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 50)

            if let pl = playlist {
                // MD3 Split Header (`fragment_playlist_detail_new.xml`: 40% collage + 60% title/actions)
                HStack(spacing: 16) {
                    PlaylistCollageView(songs: songs, cornerRadius: 24)
                        .frame(width: 132, height: 132)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(pl.name)
                            .font(CustomFontManager.shared.font(size: 24, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(2)
                        let totalMs = songs.reduce(Int64(0)) { $0 + $1.durationMs }
                        Text("\(songs.count) \(l10n.string("songs").lowercased()) • \(TimeFormatter.formatTotalDuration(totalMs))")
                            .font(CustomFontManager.shared.font(size: 12))
                            .foregroundColor(theme.textSecondary)

                        HStack(spacing: 10) {
                            Button {
                                playback.openQueue(songs, startIndex: 0, autoPlay: true)
                            } label: {
                                Label(l10n.string("action_play"), systemImage: "play.fill")
                                    .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                                    .foregroundColor(theme.onAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(theme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                playback.openAndShuffleQueue(songs)
                            } label: {
                                Image(systemName: "shuffle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(theme.accent)
                                    .frame(width: 42, height: 42)
                                    .background(theme.elevatedAccentSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)

                List {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { idx, song in
                        HStack(spacing: 12) {
                            SongArtworkView(song: song, cornerRadius: 6, size: CGSize(width: 100, height: 100))
                                .frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                                    .foregroundColor(playback.currentSong?.id == song.id ? theme.accent : theme.textPrimary)
                                    .lineLimit(1)
                                Text(song.artistName)
                                    .font(CustomFontManager.shared.font(size: 12))
                                    .foregroundColor(theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(TimeFormatter.formatMs(song.durationMs))
                                .font(CustomFontManager.shared.font(size: 12))
                                .foregroundColor(theme.textSecondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            playback.openQueue(songs, startIndex: idx, autoPlay: true)
                        }
                        .listRowBackground(theme.surface)
                    }
                    .onMove { src, dst in
                        var ids = pl.songIds
                        ids.move(fromOffsets: src, toOffset: dst)
                        library.reorderPlaylist(pl, newSongIds: ids)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            if idx < songs.count {
                                library.removeSong(songs[idx], from: pl)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, $editMode)
            }
        }
        .background(theme.surface)
    }
}

// MARK: - Genres Tab (`GenresFragment.kt` — Spotify-style rotated 30 deg art + palette tint)

struct GenresView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let onSelectGenre: (Genre) -> Void

    var body: some View {
        if library.genres.isEmpty {
            Text(l10n.string("no_genres"))
                .font(CustomFontManager.shared.font(size: 18, weight: .semibold))
                .foregroundColor(theme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.surface)
        } else {
            let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
            ScrollView {
                LazyVGrid(columns: cols, spacing: 12) {
                    ForEach(library.genres) { genre in
                        GenreCardItemView(genre: genre, theme: theme)
                            .onTapGesture { onSelectGenre(genre) }
                    }
                }
                .padding(12)
                .padding(.bottom, 72)
            }
            .background(theme.surface)
        }
    }
}

private struct GenreCardItemView: View {
    let genre: Genre
    let theme: MetroThemeColors
    @State private var palette: ArtworkPalette?

    var body: some View {
        let bg = palette.map { Color($0.backgroundColor) } ?? theme.elevatedAccentSurface
        let fg1 = palette.map { Color($0.primaryTextColor) } ?? theme.textPrimary
        let fg2 = palette.map { Color($0.secondaryTextColor) } ?? theme.textSecondary

        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(bg)

            SongArtworkView(song: genre.representativeSong, cornerRadius: 8, size: CGSize(width: 160, height: 160))
                .frame(width: 74, height: 74)
                .rotationEffect(.degrees(30))
                .offset(x: 14, y: 12)
                .shadow(color: .black.opacity(0.25), radius: 4, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(genre.name)
                    .font(CustomFontManager.shared.font(size: 15, weight: .bold))
                    .foregroundColor(fg1)
                    .lineLimit(2)
                Text("\(genre.songCount) \(L("songs").lowercased())")
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(fg2)
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .frame(height: 102)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onAppear {
            if let s = genre.representativeSong, palette == nil {
                DispatchQueue.global(qos: .utility).async {
                    let img = ArtworkPaletteExtractor.shared.artwork(for: s, targetSize: CGSize(width: 120, height: 120))
                    let p = ArtworkPaletteExtractor.shared.extractPalette(from: img, cacheKey: s.id)
                    DispatchQueue.main.async { self.palette = p }
                }
            }
        }
    }
}

struct GenreDetailsView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let genre: Genre
    let theme: MetroThemeColors
    let menuActions: SongMenuActions
    let onBack: () -> Void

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
                Text(genre.name)
                    .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                    .foregroundColor(theme.textPrimary)
                Spacer()
                Button { playback.openQueue(genre.songs, startIndex: 0, autoPlay: true) } label: {
                    Image(systemName: "play.fill")
                        .foregroundColor(theme.accent)
                        .frame(width: 40, height: 40)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 50)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(genre.songs.enumerated()), id: \.element.id) { idx, song in
                        SongRowView(
                            song: song,
                            theme: theme,
                            isPlaying: playback.currentSong?.id == song.id,
                            onTap: { playback.openQueue(genre.songs, startIndex: idx, autoPlay: true) },
                            menuActions: menuActions
                        )
                    }
                }
            }
        }
        .background(theme.surface)
    }
}

// MARK: - Folders Tab (`FoldersFragment.kt` — BreadCrumbLayout over Sandbox Documents + Import)

struct FoldersView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let menuActions: SongMenuActions

    @State private var currentRelativePath: String = ""
    @State private var showingImporter = false

    private var rootURL: URL { LibraryScanner.shared.documentsDirectoryURL }

    private var currentURL: URL {
        currentRelativePath.isEmpty ? rootURL : rootURL.appendingPathComponent(currentRelativePath)
    }

    private var breadcrumbs: [String] {
        currentRelativePath.isEmpty ? [] : currentRelativePath.split(separator: "/").map(String.init)
    }

    private var items: (folders: [URL], audioFiles: [URL]) {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: currentURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return ([], [])
        }
        var folders: [URL] = []
        var files: [URL] = []
        for u in urls {
            let isDir = (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                if currentRelativePath.isEmpty && LibraryScanner.internalExcludedFolders.contains(u.lastPathComponent) {
                    continue
                }
                folders.append(u)
            } else if LibraryScanner.supportedAudioExtensions.contains(u.pathExtension.lowercased()) {
                files.append(u)
            }
        }
        folders.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        files.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return (folders, files)
    }

    var body: some View {
        VStack(spacing: 0) {
            // BreadCrumb Bar (`BreadCrumbLayout`) + Import Button
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button {
                            currentRelativePath = ""
                        } label: {
                            Text("Documents")
                                .font(CustomFontManager.shared.font(size: 13, weight: breadcrumbs.isEmpty ? .bold : .medium))
                                .foregroundColor(breadcrumbs.isEmpty ? theme.accent : theme.textSecondary)
                        }
                        .buttonStyle(.plain)

                        ForEach(Array(breadcrumbs.enumerated()), id: \.offset) { idx, part in
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11))
                                .foregroundColor(theme.textSecondary)
                            Button {
                                currentRelativePath = breadcrumbs.prefix(idx + 1).joined(separator: "/")
                            } label: {
                                Text(part)
                                    .font(CustomFontManager.shared.font(size: 13, weight: idx == breadcrumbs.count - 1 ? .bold : .medium))
                                    .foregroundColor(idx == breadcrumbs.count - 1 ? theme.accent : theme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                Button { showingImporter = true } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(theme.accent)
                        .padding(.horizontal, 12)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 44)
            .background(theme.cardSurface)

            let listing = items
            if listing.folders.isEmpty && listing.audioFiles.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "folder")
                        .font(.system(size: 40))
                        .foregroundColor(theme.textSecondary)
                    Text(l10n.string("open_documents_hint"))
                        .font(CustomFontManager.shared.font(size: 14))
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    MetroOutlinedActionButton(
                        title: l10n.string("welcome_import_files_button"),
                        iconName: "square.and.arrow.down",
                        accentColor: theme.accent,
                        isGranted: false
                    ) {
                        showingImporter = true
                    }
                    .frame(maxWidth: 240)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(listing.folders, id: \.path) { folderURL in
                            let nextRel = currentRelativePath.isEmpty
                                ? folderURL.lastPathComponent
                                : "\(currentRelativePath)/\(folderURL.lastPathComponent)"
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(theme.badgeCircleFill)
                                        .frame(width: 45, height: 45)
                                    Image(systemName: "folder.fill")
                                        .foregroundColor(theme.accent)
                                }
                                Text(folderURL.lastPathComponent)
                                    .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                                    .foregroundColor(theme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Menu {
                                    Button {
                                        let folderSongs = songsUnder(relativePrefix: nextRel)
                                        playback.playNext(folderSongs)
                                    } label: { Label(l10n.string("action_play_next"), systemImage: "text.insert") }
                                    Button {
                                        let folderSongs = songsUnder(relativePrefix: nextRel)
                                        playback.enqueue(folderSongs)
                                    } label: { Label(l10n.string("action_add_to_playing_queue"), systemImage: "text.append") }
                                    Button {
                                        prefs.startDirectoryPath = nextRel
                                    } label: { Label(l10n.string("action_set_as_start_directory"), systemImage: "house") }
                                    Button {
                                        MetroDatabase.shared.addBlacklistPath(nextRel)
                                        library.rescan()
                                    } label: { Label(l10n.string("action_add_to_blacklist"), systemImage: "folder.badge.minus") }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .rotationEffect(.degrees(90))
                                        .foregroundColor(theme.textSecondary)
                                        .frame(width: 40, height: 44)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                            .onTapGesture { currentRelativePath = nextRel }
                        }

                        let folderSongs = listing.audioFiles.compactMap { matchSong(for: $0) }
                        ForEach(Array(folderSongs.enumerated()), id: \.element.id) { idx, song in
                            SongRowView(
                                song: song,
                                theme: theme,
                                isPlaying: playback.currentSong?.id == song.id,
                                onTap: { playback.openQueue(folderSongs, startIndex: idx, autoPlay: true) },
                                menuActions: menuActions
                            )
                        }
                    }
                }
            }
        }
        .background(theme.surface)
        .onAppear {
            if !prefs.startDirectoryPath.isEmpty {
                let candidate = rootURL.appendingPathComponent(prefs.startDirectoryPath)
                if FileManager.default.fileExists(atPath: candidate.path) {
                    currentRelativePath = prefs.startDirectoryPath
                }
            }
        }
        .sheet(isPresented: $showingImporter) {
            DocumentPickerView(contentTypes: [.audio, .folder], allowsMultipleSelection: true) { urls in
                DispatchQueue.global(qos: .userInitiated).async {
                    _ = LibraryScanner.shared.importFilesToDocuments(urls)
                    DispatchQueue.main.async {
                        prefs.documentsSourceEnabled = true
                        library.rescan()
                    }
                }
            }
        }
    }

    private func matchSong(for url: URL) -> Song? {
        let stdPath = url.standardizedFileURL.path
        let rootPath = rootURL.standardizedFileURL.path
        var rel = stdPath
        if rel.hasPrefix(rootPath) {
            rel = String(rel.dropFirst(rootPath.count))
            if rel.hasPrefix("/") { rel.removeFirst() }
        }
        return library.songs.first { $0.dataPath == rel }
    }

    private func songsUnder(relativePrefix: String) -> [Song] {
        let lower = relativePrefix.lowercased()
        return library.songs.filter {
            $0.source == .sandbox && ($0.dataPath.lowercased().hasPrefix(lower + "/") || $0.dataPath.lowercased() == lower)
        }
    }
}
