import SwiftUI

/// Main Application Shell mirroring Metro Android `MainActivity` + `AbsSlidingMusicPanelActivity`:
/// - Active tab container (`Home`, `Songs`, `Albums`, `Artists`, `Playlists`, `Genres`, `Folders`, `Search`)
/// - Sliding Now Playing Panel with exact alpha crossfade physics (`miniPlayer = 1 - p/0.2`, `player = (p-0.2)/0.2`)
/// - Material 3 `TintedBottomNavigationView` (80pt height, active pill `accent @ 14%`, hides in One-Tab mode)
struct MainShellView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.colorScheme) var colorScheme

    @State private var selectedTab: LibraryCategory = .home
    @State private var isPlayerExpanded: Bool = false
    @State private var playerDragOffset: CGFloat = 0
    @State private var showingSearchSheet: Bool = false
    @State private var showingSettingsSheet: Bool = false
    @State private var showingQueueSheet: Bool = false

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

    private var hasActiveSong: Bool {
        playback.currentSong != nil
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
            let bottomNavHeight: CGFloat = isOneTabMode ? 0 : 68
            let miniHeight: CGFloat = hasActiveSong ? 56 : 0

            ZStack(alignment: .bottom) {
                // 1. Main Tab Content Area
                NavigationView {
                    VStack(spacing: 0) {
                        topAppBar
                        activeTabBody
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(.bottom, bottomNavHeight + miniHeight)
                    .background(theme.surface.ignoresSafeArea())
                    .navigationBarHidden(true)
                }
                .navigationViewStyle(.stack)

                // 2. Collapsed Mini-Player anchored right above Bottom Nav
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
                if !isOneTabMode {
                    bottomNavigationBar
                        .offset(y: progress * 160)
                        .opacity(Double(max(0, 1.0 - progress)))
                }

                // 4. Expanded Now Playing Sliding Panel
                if hasActiveSong && (isPlayerExpanded || progress > 0.05) {
                    PlayerShellPlaceholderView(
                        theme: theme,
                        onCollapse: {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                                isPlayerExpanded = false
                                playerDragOffset = 0
                            }
                        },
                        onOpenQueue: {
                            showingQueueSheet = true
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.surface.ignoresSafeArea())
                    .offset(y: isPlayerExpanded ? max(0, playerDragOffset) : screenHeight * (1 - progress))
                    .opacity(isPlayerExpanded ? 1.0 : playerAlpha)
                    .gesture(
                        DragGesture(minimumDistance: 20)
                            .onChanged { value in
                                if value.translation.height > 0 {
                                    playerDragOffset = value.translation.height
                                }
                            }
                            .onEnded { value in
                                if value.translation.height > 120 {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                                        isPlayerExpanded = false
                                        playerDragOffset = 0
                                    }
                                } else {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                        playerDragOffset = 0
                                    }
                                }
                            }
                    )
                    .zIndex(20)
                }
            }
            .background(theme.surface.ignoresSafeArea())
        }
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
        .sheet(isPresented: $showingSettingsSheet) {
            Milestone1QuickSettingsSheet(theme: theme)
                .environmentObject(prefs)
                .environmentObject(library)
                .environmentObject(playback)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingSearchSheet) {
            Milestone1QuickSearchSheet(theme: theme)
                .environmentObject(library)
                .environmentObject(playback)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingQueueSheet) {
            Milestone1QuickQueueSheet(theme: theme)
                .environmentObject(playback)
                .environmentObject(l10n)
        }
    }

    // MARK: - Top App Bar (`TopAppBarLayout`: Simple Centered vs Collapsing)

    private var topAppBar: some View {
        HStack(spacing: 12) {
            Button {
                showingSearchSheet = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)

            Spacer()

            Text(selectedTab == .home ? l10n.string("app_name") : l10n.string(selectedTab.titleKey))
                .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                .foregroundColor(theme.textPrimary)

            Spacer()

            Button {
                showingSettingsSheet = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .frame(height: 52)
        .background(theme.surface)
    }

    // MARK: - Bottom Navigation Bar (`TintedBottomNavigationView`)

    private var bottomNavigationBar: some View {
        HStack(spacing: 0) {
            ForEach(visibleTabs, id: \.self) { category in
                let selected = (selectedTab == category)
                Button {
                    selectedTab = category
                    prefs.lastUsedTab = category
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if selected {
                                Capsule()
                                    .fill(theme.activeIndicatorPill)
                                    .frame(width: 56, height: 30)
                            }
                            Image(systemName: category.systemImage)
                                .font(.system(size: 18, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? theme.accent : theme.textSecondary)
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

    // MARK: - Active Tab Content (Milestone 1 Foundation — expanded in Milestone 2)

    @ViewBuilder
    private var activeTabBody: some View {
        if library.isScanning && library.songs.isEmpty {
            VStack(spacing: 12) {
                ProgressView().tint(theme.accent)
                Text(l10n.string("rescan_library"))
                    .font(CustomFontManager.shared.font(size: 14))
                    .foregroundColor(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if library.songs.isEmpty {
            VStack(spacing: 12) {
                Text("¯\\_(ツ)_/¯")
                    .font(CustomFontManager.shared.font(size: 32, weight: .medium))
                    .foregroundColor(theme.textSecondary)
                Text(l10n.string("empty"))
                    .font(CustomFontManager.shared.font(size: 20, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                Text(l10n.string("open_documents_hint"))
                    .font(CustomFontManager.shared.font(size: 14))
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                MetroOutlinedActionButton(
                    title: l10n.string("rescan_library"),
                    iconName: "arrow.clockwise",
                    accentColor: theme.accent,
                    isGranted: false
                ) {
                    library.rescan()
                }
                .frame(maxWidth: 240)
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(Array(library.songs.enumerated()), id: \.element.id) { idx, song in
                        Button {
                            playback.openQueue(library.songs, startIndex: idx, autoPlay: true)
                        } label: {
                            HStack(spacing: 14) {
                                SongArtworkView(song: song, cornerRadius: 8, size: CGSize(width: 120, height: 120))
                                    .frame(width: 45, height: 45)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(song.title)
                                        .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                                        .foregroundColor(playback.currentSong?.id == song.id ? theme.accent : theme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(song.artistName) • \(TimeFormatter.formatMs(song.durationMs))")
                                        .font(CustomFontManager.shared.font(size: 12))
                                        .foregroundColor(theme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Milestone 1 Now Playing View (full 21-theme engine arrives in Milestone 3).
struct PlayerShellPlaceholderView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    let theme: MetroThemeColors
    let onCollapse: () -> Void
    let onOpenQueue: () -> Void

    @State private var sliderValue: Double = 0
    @State private var isSeeking = false

    var body: some View {
        if let song = playback.currentSong {
            VStack(spacing: 18) {
                HStack {
                    Button(action: onCollapse) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button(action: onOpenQueue) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)

                SongArtworkView(song: song, cornerRadius: 16, size: CGSize(width: 640, height: 640))
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal, 24)
                    .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 8)

                VStack(spacing: 4) {
                    Text(song.title)
                        .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)
                    Text(song.artistName)
                        .font(CustomFontManager.shared.font(size: 15))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 24)

                HStack(spacing: 10) {
                    Text(TimeFormatter.formatMs(isSeeking ? Int64(sliderValue) : playback.currentTimeMs))
                        .font(CustomFontManager.shared.font(size: 12))
                        .foregroundColor(theme.textSecondary)
                        .frame(width: 44, alignment: .leading)
                    MetroSlider(
                        value: Binding(
                            get: { isSeeking ? sliderValue : Double(playback.currentTimeMs) },
                            set: { sliderValue = $0 }
                        ),
                        range: 0...max(1, Double(playback.durationMs)),
                        activeColor: theme.accent,
                        inactiveColor: theme.accent.opacity(0.24)
                    ) { editing in
                        isSeeking = editing
                        if !editing {
                            playback.seek(toMs: Int64(sliderValue))
                        }
                    }
                    Text(TimeFormatter.formatMs(playback.durationMs))
                        .font(CustomFontManager.shared.font(size: 12))
                        .foregroundColor(theme.textSecondary)
                        .frame(width: 44, alignment: .trailing)
                }
                .padding(.horizontal, 16)

                HStack(spacing: 24) {
                    Button { playback.cycleRepeatMode() } label: {
                        Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 20))
                            .foregroundColor(playback.repeatMode == .none ? theme.textSecondary : theme.accent)
                    }
                    .buttonStyle(.plain)

                    Button { playback.playPreviousTrack() } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 26))
                            .foregroundColor(theme.textPrimary)
                    }
                    .buttonStyle(.plain)

                    MetroPlayFAB(
                        isPlaying: playback.isPlaying,
                        isCircular: prefs.isCirclePlayButton,
                        backgroundColor: theme.accent,
                        foregroundColor: theme.onAccent,
                        size: 62,
                        iconSize: 24
                    ) {
                        playback.togglePlayPause()
                    }

                    Button { playback.playNextTrack() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 26))
                            .foregroundColor(theme.textPrimary)
                    }
                    .buttonStyle(.plain)

                    Button { playback.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 20))
                            .foregroundColor(playback.shuffleMode == .on ? theme.accent : theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)

                Spacer()
            }
            .padding(.top, 8)
            .background(theme.surface.ignoresSafeArea())
        }
    }
}

struct Milestone1QuickSettingsSheet: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode
    let theme: MetroThemeColors

    var body: some View {
        NavigationView {
            Form {
                Section(l10n.string("music_sources_title")) {
                    Toggle(l10n.string("source_itunes"), isOn: $prefs.iTunesSourceEnabled)
                    Toggle(l10n.string("source_documents"), isOn: $prefs.documentsSourceEnabled)
                    Button(l10n.string("rescan_library")) { library.rescan() }
                }
                Section(l10n.string("pref_header_general")) {
                    Picker(l10n.string("general_theme_title"), selection: $prefs.generalTheme) {
                        Text(l10n.string("follow_system")).tag(ThemeMode.auto)
                        Text(l10n.string("clearly_white")).tag(ThemeMode.light)
                        Text(l10n.string("kinda_dark")).tag(ThemeMode.dark)
                    }
                    Toggle(l10n.string("black_theme_name"), isOn: $prefs.isBlackTheme)
                    Picker(l10n.string("pref_language_name"), selection: $l10n.languageCode) {
                        Text(l10n.string("system_default")).tag("auto")
                        Text("English").tag("en")
                        Text("Tiếng Việt").tag("vi")
                    }
                }
            }
            .navigationTitle(l10n.string("action_settings"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}

struct Milestone1QuickSearchSheet: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode
    let theme: MetroThemeColors
    @State private var query = ""

    private var results: [Song] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return library.songs.filter {
            VietnameseSearchEngine.matches(candidate: $0.title, query: query) ||
            VietnameseSearchEngine.matches(candidate: $0.artistName, query: query) ||
            VietnameseSearchEngine.matches(candidate: $0.albumName, query: query)
        }
    }

    var body: some View {
        NavigationView {
            VStack {
                TextField(l10n.string("action_search"), text: $query)
                    .textFieldStyle(.roundedBorder)
                    .padding()
                List(results) { song in
                    Button {
                        playback.playNext([song])
                        playback.playNextTrack()
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        VStack(alignment: .leading) {
                            Text(song.title).foregroundColor(.primary)
                            Text(song.artistName).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(l10n.string("action_search"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}

struct Milestone1QuickQueueSheet: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode
    let theme: MetroThemeColors

    var body: some View {
        NavigationView {
            List {
                ForEach(Array(playback.playingQueue.enumerated()), id: \.offset) { idx, song in
                    Button {
                        playback.playSong(at: idx)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(song.title)
                                    .foregroundColor(idx == playback.currentIndex ? theme.accent : .primary)
                                Text(song.artistName)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .opacity(idx <= playback.currentIndex ? 0.55 : 1.0)
                    }
                }
                .onMove { playback.moveSong(from: $0, to: $1) }
                .onDelete { offsets in
                    for idx in offsets.sorted(by: >) {
                        playback.removeSong(at: idx)
                    }
                }
            }
            .navigationTitle(l10n.string("playing_queue"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}
