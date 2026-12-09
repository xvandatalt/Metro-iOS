import SwiftUI

enum MainNavigationRoute: Equatable {
    case album(Album)
    case artist(Artist)
    case playlist(Int64)
    case genre(Genre)
    case detailList(DetailListType)
}

/// Complete Metro-iOS Main Shell mirroring `MainActivity` + `AbsSlidingMusicPanelActivity`:
/// - All 8 configurable tabs + Detail navigation stack
/// - Sliding Now Playing Panel hosting ALL 21 Now Playing Themes (`PlayerContainerView`)
/// - Mini-Player (56pt) + Material 3 `TintedBottomNavigationView` (68pt)
/// - Full Settings (4 groups / 9 screens), Lyrics, Driving Mode, Sleep Timer, Speed/Pitch, Bookmarks, 10-band EQ, Tag Editor, Share & Story Card
struct MainShellView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @EnvironmentObject var fontManager: CustomFontManager
    @Environment(\.colorScheme) var colorScheme

    @Namespace private var tabNavNamespace
    @State private var selectedTab: LibraryCategory = .home
    @State private var navStack: [MainNavigationRoute] = []
    @State private var isPlayerExpanded: Bool = false
    @State private var playerDragOffset: CGFloat = 0

    // Modal Sheets & Dialogs
    @State private var showingSearchSheet = false
    @State private var showingSettingsSheet = false
    @State private var showingQueueSheet = false
    @State private var showingLyricsSheet = false
    @State private var showingPlayerMenuSheet = false
    @State private var showingSleepTimer = false
    @State private var showingPlaybackSpeed = false
    @State private var showingBookmarks = false
    @State private var showingDriveMode = false
    @State private var showingEqualizer = false
    @State private var showingCreatePlaylist = false
    @State private var showingImportPlaylist = false
    @State private var songsForAddToPlaylist: [Song]?
    @State private var detailSong: Song?
    @State private var shareSong: Song?
    @State private var tagEditorSong: Song?
    @State private var toastMessage: String?

    private var theme: MetroThemeColors {
        let dynamicPalette = prefs.isMaterialYou ? playback.currentPalette : nil
        return MetroThemeColors.resolve(prefs: prefs, systemColorScheme: colorScheme, dynamicArtworkPalette: dynamicPalette)
    }

    private var visibleTabs: [LibraryCategory] {
        prefs.visibleCategories
    }

    private var isOneTabMode: Bool {
        visibleTabs.count <= 1
    }

    private var showBottomNav: Bool {
        !isOneTabMode && navStack.isEmpty
    }

    private var hasActiveSong: Bool {
        playback.currentSong != nil
    }

    private var songMenuActions: SongMenuActions {
        SongMenuActions(
            onPlayNext: { playback.playNext([$0]) },
            onEnqueue: { playback.enqueue([$0]) },
            onAddToPlaylist: { songsForAddToPlaylist = $0 },
            onGoToAlbum: { navigateToAlbum(of: $0) },
            onGoToArtist: { navigateToArtist(of: $0) },
            onShare: { shareSong = $0 },
            onShowDetails: { detailSong = $0 },
            onTagEditor: { tagEditorSong = $0 },
            onBlacklistFolder: { song in
                let folder = (song.dataPath as NSString).deletingLastPathComponent
                if !folder.isEmpty {
                    MetroDatabase.shared.addBlacklistPath(folder)
                    library.rescan()
                    showToast(l10n.string("added_to_blacklist", fallback: "Folder added to blacklist"))
                }
            },
            onHideSong: { song in
                library.hideSong(song)
                showToast(l10n.string("song_hidden_from_library", fallback: "Song hidden from your library"))
            },
            onDeleteSong: { song in
                if library.deleteSandboxSong(song) {
                    showToast(l10n.string("deleted_x_songs", fallback: "Deleted song"))
                } else {
                    showToast(l10n.string("itunes_readonly_notice"))
                }
            }
        )
    }

    private var playerActions: PlayerActions {
        PlayerActions(
            onCollapse: { collapsePlayer() },
            onOpenQueue: { showingQueueSheet = true },
            onOpenLyrics: { showingLyricsSheet = true },
            onOpenMenu: { showingPlayerMenuSheet = true },
            onOpenSleepTimer: { showingSleepTimer = true },
            onOpenPlaybackSpeed: { showingPlaybackSpeed = true },
            onOpenBookmarks: { showingBookmarks = true },
            onOpenDriveMode: { showingDriveMode = true },
            onOpenEqualizer: { showingEqualizer = true },
            onGoToAlbum: { song in
                collapsePlayer()
                navigateToAlbum(of: song)
            },
            onGoToArtist: { song in
                collapsePlayer()
                navigateToArtist(of: song)
            },
            onAddToPlaylist: { songsForAddToPlaylist = [$0] },
            onShare: { shareSong = $0 },
            onShowDetails: { detailSong = $0 },
            onTagEditor: { tagEditorSong = $0 },
            onDeleteSong: { song in
                if library.deleteSandboxSong(song) {
                    showToast(l10n.string("deleted_x_songs", fallback: "Deleted song"))
                } else {
                    showToast(l10n.string("itunes_readonly_notice"))
                }
            }
        )
    }

    var body: some View {
        GeometryReader { geo in
            let screenHeight = max(1, geo.size.height)
            let progress: CGFloat = {
                if isPlayerExpanded {
                    return max(0, min(1, 1.0 - (max(0, playerDragOffset) / screenHeight)))
                } else {
                    return max(0, min(1, (-min(0, playerDragOffset)) / screenHeight))
                }
            }()
            let miniAlpha = Double(max(0, min(1, 1.0 - (progress / 0.2))))
            let playerAlpha = Double(max(0, min(1, (progress - 0.2) / 0.2)))
            let bottomNavHeight: CGFloat = showBottomNav ? 68 : 0
            let miniHeight: CGFloat = hasActiveSong ? 56 : 0

            ZStack(alignment: .bottom) {
                // 1. Main Content (Root Tab OR Detail Route with smooth slide transition)
                ZStack {
                    VStack(spacing: 0) {
                        if selectedTab != .search {
                            topAppBar
                        }
                        activeTabBody
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .id(selectedTab)
                            .transition(.opacity.animation(.easeInOut(duration: 0.18)))
                    }

                    if let currentRoute = navStack.last {
                        detailRouteView(currentRoute)
                            .background(theme.surface.ignoresSafeArea())
                            .transition(.asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .trailing).combined(with: .opacity)
                            ))
                            .zIndex(5)
                    }
                }
                .animation(.spring(response: 0.34, dampingFraction: 0.86), value: navStack.count)
                .padding(.bottom, bottomNavHeight + miniHeight)
                .background(theme.surface.ignoresSafeArea())

                // 2. Collapsed Mini-Player anchored above Bottom Nav
                if hasActiveSong && !isPlayerExpanded {
                    MiniPlayerView(theme: theme) {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                            isPlayerExpanded = true
                        }
                    }
                    .opacity(miniAlpha)
                    .padding(.bottom, bottomNavHeight)
                    .transition(.move(edge: .bottom))
                }

                // 3. Material 3 Tinted Bottom Navigation Bar
                if showBottomNav {
                    bottomNavigationBar
                        .offset(y: progress * 160)
                        .opacity(Double(max(0, 1.0 - progress)))
                }

                // 4. Expanded Now Playing Sliding Panel (All 21 Themes!)
                if hasActiveSong && (isPlayerExpanded || progress > 0.05) {
                    PlayerContainerView(theme: theme, actions: playerActions)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(y: isPlayerExpanded ? max(0, playerDragOffset) : screenHeight * (1 - progress))
                        .opacity(isPlayerExpanded ? 1.0 : playerAlpha)
                        .gesture(
                            DragGesture(minimumDistance: 24)
                                .onChanged { value in
                                    if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                                        playerDragOffset = value.translation.height
                                    }
                                }
                                .onEnded { value in
                                    if value.translation.height > 120 {
                                        collapsePlayer()
                                    } else {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                            playerDragOffset = 0
                                        }
                                    }
                                }
                        )
                        .zIndex(20)
                }

                // 5. Toast feedback overlay
                if let toast = toastMessage {
                    Text(toast)
                        .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.84))
                        .clipShape(Capsule())
                        .padding(.bottom, bottomNavHeight + miniHeight + 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(30)
                }
            }
            .background(theme.surface.ignoresSafeArea())
        }
        .statusBar(hidden: prefs.isFullScreenMode)
        .onAppear {
            if prefs.rememberLastTab && visibleTabs.contains(prefs.lastUsedTab) {
                selectedTab = prefs.lastUsedTab
            } else {
                selectedTab = visibleTabs.first ?? .home
            }
            library.rescan()
        }
        .onChange(of: library.songs.count) { _ in
            playback.restoreSavedQueueIfNeeded(using: library)
        }
        .onChange(of: prefs.songSortOrder) { _ in library.rebuildDerivedCollections() }
        .onChange(of: prefs.albumSortOrder) { _ in library.rebuildDerivedCollections() }
        .onChange(of: prefs.artistSortOrder) { _ in library.rebuildDerivedCollections() }
        .onChange(of: prefs.playlistSortOrder) { _ in library.rebuildDerivedCollections() }
        .onChange(of: prefs.albumArtistsOnly) { _ in library.rebuildDerivedCollections() }
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsRootView(theme: theme)
                .environmentObject(prefs)
                .environmentObject(library)
                .environmentObject(playback)
                .environmentObject(l10n)
                .environmentObject(fontManager)
        }
        .sheet(isPresented: $showingSearchSheet) {
            SearchView(
                theme: theme,
                menuActions: songMenuActions,
                onSelectAlbum: { navStack.append(.album($0)) },
                onSelectArtist: { navStack.append(.artist($0)) },
                onSelectPlaylist: { navStack.append(.playlist($0.id)) },
                onSelectGenre: { navStack.append(.genre($0)) },
                onDismiss: { showingSearchSheet = false }
            )
            .environmentObject(library)
            .environmentObject(playback)
            .environmentObject(l10n)
        }
        .sheet(isPresented: $showingQueueSheet) {
            QueueView(theme: theme)
                .environmentObject(playback)
                .environmentObject(l10n)
        }
        .fullScreenCover(isPresented: $showingLyricsSheet) {
            FullLyricsView()
                .environmentObject(playback)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
        .fullScreenCover(isPresented: $showingDriveMode) {
            DrivingModeView()
                .environmentObject(playback)
                .environmentObject(library)
                .environmentObject(prefs)
        }
        .sheet(isPresented: $showingPlayerMenuSheet) {
            if let song = playback.currentSong {
                PlayerMenuSheet(song: song, theme: theme, actions: playerActions)
                    .environmentObject(playback)
                    .environmentObject(library)
                    .environmentObject(prefs)
                    .environmentObject(l10n)
            }
        }
        .sheet(isPresented: $showingSleepTimer) {
            SleepTimerDialog(theme: theme)
                .environmentObject(playback)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingPlaybackSpeed) {
            PlaybackSpeedDialog(theme: theme)
                .environmentObject(playback)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingBookmarks) {
            if let song = playback.currentSong {
                BookmarksDialog(song: song, theme: theme)
                    .environmentObject(playback)
                    .environmentObject(l10n)
            }
        }
        .sheet(isPresented: $showingEqualizer) {
            EqualizerDialog(theme: theme)
                .environmentObject(playback)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingCreatePlaylist) {
            CreatePlaylistDialog(theme: theme)
                .environmentObject(library)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingImportPlaylist) {
            ImportPlaylistDialog(theme: theme)
                .environmentObject(library)
                .environmentObject(l10n)
        }
        .sheet(isPresented: Binding(get: { songsForAddToPlaylist != nil }, set: { if !$0 { songsForAddToPlaylist = nil } })) {
            if let songs = songsForAddToPlaylist {
                AddToPlaylistDialog(songs: songs, theme: theme)
                    .environmentObject(library)
                    .environmentObject(l10n)
            }
        }
        .sheet(item: $detailSong) { s in
            SongDetailDialog(song: s, theme: theme)
                .environmentObject(l10n)
        }
        .sheet(item: $shareSong) { s in
            SongShareDialog(song: s, theme: theme)
                .environmentObject(l10n)
        }
        .sheet(item: $tagEditorSong) { s in
            SongTagEditorView(song: s, theme: theme)
                .environmentObject(library)
                .environmentObject(l10n)
        }
    }

    // MARK: - Helpers

    private func collapsePlayer() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            isPlayerExpanded = false
            playerDragOffset = 0
        }
    }

    private func navigateToAlbum(of song: Song) {
        if let alb = library.albums.first(where: { $0.id == song.albumId }) {
            navStack.append(.album(alb))
        }
    }

    private func navigateToArtist(of song: Song) {
        if let art = library.artists.first(where: { $0.id == song.artistId || $0.name == song.artistName }) {
            navStack.append(.artist(art))
        }
    }

    // MARK: - Top App Bar

    private var topAppBar: some View {
        HStack(spacing: 8) {
            Button { showingSearchSheet = true } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)

            Spacer()

            Text(selectedTab == .home ? l10n.string("app_name") : l10n.string(selectedTab.titleKey))
                .font(CustomFontManager.shared.font(size: prefs.appBarMode == .collapsing ? 24 : 20, weight: .bold))
                .foregroundColor(theme.textPrimary)

            Spacer()

            if selectedTab == .home || selectedTab == .genres {
                Button { showingSettingsSheet = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
            } else {
                Menu {
                    tabOverflowMenuContent
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: prefs.appBarMode == .collapsing ? 64 : 52)
        .background(theme.surface)
    }

    @ViewBuilder
    private var tabOverflowMenuContent: some View {
        switch selectedTab {
        case .songs:
            Menu(l10n.string("sort_order")) {
                Picker(l10n.string("sort_order"), selection: $prefs.songSortOrder) {
                    Text(l10n.string("sort_order_a_z")).tag(SongSortOrder.aToZ)
                    Text(l10n.string("sort_order_z_a")).tag(SongSortOrder.zToA)
                    Text(l10n.string("sort_order_artist")).tag(SongSortOrder.artist)
                    Text(l10n.string("sort_order_album")).tag(SongSortOrder.album)
                    Text(l10n.string("sort_order_year")).tag(SongSortOrder.year)
                    Text(l10n.string("sort_order_date")).tag(SongSortOrder.dateAdded)
                    Text(l10n.string("sort_order_date_modified")).tag(SongSortOrder.dateModified)
                    Text(l10n.string("sort_order_composer")).tag(SongSortOrder.composer)
                    Text(l10n.string("album_artist")).tag(SongSortOrder.albumArtist)
                }
            }
            Menu(l10n.string("grid_size")) {
                Picker(l10n.string("grid_size"), selection: $prefs.songGridSize) {
                    ForEach(1...4, id: \.self) { n in Text("\(n)").tag(n) }
                }
            }
            Menu(l10n.string("grid_style_label", fallback: "Grid style")) {
                Picker("Grid Style", selection: $prefs.songGridStyle) {
                    ForEach(GridStyle.allCases) { st in
                        Text(l10n.string(st.titleKey, fallback: "\(st)")).tag(st)
                    }
                }
            }
        case .albums:
            Menu(l10n.string("sort_order")) {
                Picker(l10n.string("sort_order"), selection: $prefs.albumSortOrder) {
                    Text(l10n.string("sort_order_a_z")).tag(AlbumSortOrder.aToZ)
                    Text(l10n.string("sort_order_z_a")).tag(AlbumSortOrder.zToA)
                    Text(l10n.string("album_artist")).tag(AlbumSortOrder.artist)
                    Text(l10n.string("sort_order_year")).tag(AlbumSortOrder.year)
                    Text(l10n.string("sort_order_num_songs")).tag(AlbumSortOrder.numberOfSongs)
                }
            }
            Menu(l10n.string("grid_size")) {
                Picker(l10n.string("grid_size"), selection: $prefs.albumGridSize) {
                    ForEach(1...4, id: \.self) { n in Text("\(n)").tag(n) }
                }
            }
            Menu(l10n.string("grid_style_label", fallback: "Grid style")) {
                Picker("Grid Style", selection: $prefs.albumGridStyle) {
                    ForEach(GridStyle.allCases) { st in
                        Text(l10n.string(st.titleKey, fallback: "\(st)")).tag(st)
                    }
                }
            }
        case .artists:
            Menu(l10n.string("sort_order")) {
                Picker(l10n.string("sort_order"), selection: $prefs.artistSortOrder) {
                    Text(l10n.string("sort_order_a_z")).tag(ArtistSortOrder.aToZ)
                    Text(l10n.string("sort_order_z_a")).tag(ArtistSortOrder.zToA)
                }
            }
            Button {
                prefs.albumArtistsOnly.toggle()
            } label: {
                Label(l10n.string("album_artist"), systemImage: prefs.albumArtistsOnly ? "checkmark.circle.fill" : "circle")
            }
            Menu(l10n.string("grid_size")) {
                Picker(l10n.string("grid_size"), selection: $prefs.artistGridSize) {
                    ForEach(1...4, id: \.self) { n in Text("\(n)").tag(n) }
                }
            }
            Menu(l10n.string("grid_style_label", fallback: "Grid style")) {
                Picker("Grid Style", selection: $prefs.artistGridStyle) {
                    ForEach(GridStyle.allCases) { st in
                        Text(l10n.string(st.titleKey, fallback: "\(st)")).tag(st)
                    }
                }
            }
        case .playlists:
            Button { showingCreatePlaylist = true } label: { Label(l10n.string("new_playlist_title"), systemImage: "plus") }
            Button { showingImportPlaylist = true } label: { Label(l10n.string("import_playlist"), systemImage: "square.and.arrow.down") }
            Menu(l10n.string("sort_order")) {
                Picker(l10n.string("sort_order"), selection: $prefs.playlistSortOrder) {
                    Text(l10n.string("sort_order_a_z")).tag(PlaylistSortOrder.aToZ)
                    Text(l10n.string("sort_order_z_a")).tag(PlaylistSortOrder.zToA)
                    Text(l10n.string("sort_order_num_songs")).tag(PlaylistSortOrder.songCountAsc)
                    Text(l10n.string("sort_order_num_songs_desc")).tag(PlaylistSortOrder.songCountDesc)
                }
            }
        case .folders:
            Button { library.rescan() } label: { Label(l10n.string("rescan_library"), systemImage: "arrow.clockwise") }
        default:
            EmptyView()
        }
        Divider()
        Button { showingSettingsSheet = true } label: {
            Label(l10n.string("action_settings"), systemImage: "gearshape")
        }
    }

    // MARK: - Active Tab Content

    @ViewBuilder
    private var activeTabBody: some View {
        switch selectedTab {
        case .home:
            HomeView(
                theme: theme,
                onNavigateAlbum: { navStack.append(.album($0)) },
                onNavigateArtist: { navStack.append(.artist($0)) },
                onNavigateDetailList: { navStack.append(.detailList($0)) }
            )
        case .songs:
            SongsView(theme: theme, menuActions: songMenuActions)
        case .albums:
            AlbumsView(theme: theme, onSelectAlbum: { navStack.append(.album($0)) })
        case .artists:
            ArtistsView(theme: theme, onSelectArtist: { navStack.append(.artist($0)) })
        case .playlists:
            PlaylistsView(
                theme: theme,
                onSelectPlaylist: { navStack.append(.playlist($0.id)) },
                onNewPlaylist: { showingCreatePlaylist = true },
                onImportPlaylist: { showingImportPlaylist = true }
            )
        case .genres:
            GenresView(theme: theme, onSelectGenre: { navStack.append(.genre($0)) })
        case .folders:
            FoldersView(theme: theme, menuActions: songMenuActions)
        case .search:
            SearchView(
                theme: theme,
                menuActions: songMenuActions,
                onSelectAlbum: { navStack.append(.album($0)) },
                onSelectArtist: { navStack.append(.artist($0)) },
                onSelectPlaylist: { navStack.append(.playlist($0.id)) },
                onSelectGenre: { navStack.append(.genre($0)) }
            )
        }
    }

    // MARK: - Detail Route Stack

    @ViewBuilder
    private func detailRouteView(_ route: MainNavigationRoute) -> some View {
        switch route {
        case .album(let album):
            AlbumDetailsView(
                album: album,
                theme: theme,
                menuActions: songMenuActions,
                onSelectArtist: { navStack.append(.artist($0)) },
                onSelectAlbum: { navStack.append(.album($0)) },
                onBack: { _ = navStack.popLast() }
            )
        case .artist(let artist):
            ArtistDetailsView(
                artist: artist,
                theme: theme,
                menuActions: songMenuActions,
                onSelectAlbum: { navStack.append(.album($0)) },
                onBack: { _ = navStack.popLast() }
            )
        case .playlist(let pid):
            PlaylistDetailsView(
                playlistId: pid,
                theme: theme,
                menuActions: songMenuActions,
                onBack: { _ = navStack.popLast() }
            )
        case .genre(let genre):
            GenreDetailsView(
                genre: genre,
                theme: theme,
                menuActions: songMenuActions,
                onBack: { _ = navStack.popLast() }
            )
        case .detailList(let type):
            DetailListView(
                type: type,
                theme: theme,
                menuActions: songMenuActions,
                onSelectAlbum: { navStack.append(.album($0)) },
                onSelectArtist: { navStack.append(.artist($0)) },
                onBack: { _ = navStack.popLast() }
            )
        }
    }

    // MARK: - Bottom Navigation Bar (Animated Matched-Geometry Material 3 Pill)

    private var bottomNavigationBar: some View {
        HStack(spacing: 0) {
            ForEach(visibleTabs, id: \.self) { category in
                let selected = (selectedTab == category)
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                        selectedTab = category
                    }
                    prefs.lastUsedTab = category
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if selected {
                                Capsule()
                                    .fill(theme.activeIndicatorPill)
                                    .matchedGeometryEffect(id: "activeTabPill", in: tabNavNamespace)
                                    .frame(width: 56, height: 30)
                            }
                            Image(systemName: category.systemImage)
                                .font(.system(size: 18, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? theme.accent : theme.textSecondary)
                                .scaleEffect(selected ? 1.08 : 0.96)
                                .animation(.spring(response: 0.28, dampingFraction: 0.72), value: selected)
                        }
                        .frame(height: 30)

                        if shouldShowTabLabel(selected: selected) {
                            Text(l10n.string(category.titleKey))
                                .font(CustomFontManager.shared.font(size: 11, weight: selected ? .semibold : .medium))
                                .foregroundColor(selected ? theme.accent : theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 68)
        .background(theme.slidingPanelSurface.ignoresSafeArea(edges: .bottom))
    }

    private func shouldShowTabLabel(selected: Bool) -> Bool {
        switch prefs.tabTitleMode {
        case .labeled: return true
        case .selected: return selected
        case .unlabeled: return false
        case .auto: return visibleTabs.count <= 5
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toastMessage = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            withAnimation {
                if toastMessage == text { toastMessage = nil }
            }
        }
    }
}
