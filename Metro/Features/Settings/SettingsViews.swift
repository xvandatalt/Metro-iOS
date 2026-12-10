import SwiftUI
import WebKit
import UniformTypeIdentifiers

// MARK: - Root Settings Screen (`MainSettingsFragment`: 4 Groups)

struct SettingsRootView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @EnvironmentObject var fontManager: CustomFontManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors

    var body: some View {
        NavigationView {
            List {
                // Group 1: Appearance
                Section(l10n.string("settings_group_appearance", fallback: "Appearance")) {
                    NavigationLink(destination: AppearanceSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("look_and_feel"), subtitle: l10n.string("look_and_feel_summary"), icon: "paintpalette.fill")
                    }
                    NavigationLink(destination: NowPlayingSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("now_playing"), subtitle: l10n.string("now_playing_summary"), icon: "play.circle.fill")
                    }
                    NavigationLink(destination: PersonalizeSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("personalize"), subtitle: l10n.string("personalize_summary"), icon: "sparkles")
                    }
                    NavigationLink(destination: ImagesSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("images"), subtitle: l10n.string("images_summary"), icon: "photo.fill")
                    }
                }

                // Group 2: Playback
                Section(l10n.string("settings_group_playback", fallback: "Playback")) {
                    NavigationLink(destination: AudioSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("audio"), subtitle: l10n.string("audio_summary"), icon: "waveform")
                    }
                }

                // Group 3: Library and Data
                Section(l10n.string("settings_group_library_data", fallback: "Library and data")) {
                    NavigationLink(destination: OtherLibrarySettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("others"), subtitle: l10n.string("others_summary"), icon: "books.vertical.fill")
                    }
                    NavigationLink(destination: BackupRestoreSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("backup_restore_title"), subtitle: l10n.string("backup_restore_settings_summary"), icon: "externaldrive.fill")
                    }
                }

                // Group 4: Information
                Section(l10n.string("settings_group_information", fallback: "Information")) {
                    NavigationLink(destination: AboutSettingsView(theme: theme)) {
                        settingsRow(title: l10n.string("action_about"), subtitle: "Metro 26.09.26", icon: "info.circle.fill")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(l10n.string("action_settings"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }

    private func settingsRow(title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(theme.badgeCircleFill)
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(theme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CustomFontManager.shared.font(size: 15, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                Text(subtitle)
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - 1. Appearance & Colors (`ThemeSettingsFragment`)

struct AppearanceSettingsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @EnvironmentObject var fontManager: CustomFontManager
    let theme: MetroThemeColors

    @State private var showingFontPicker = false
    @State private var fontError: String?

    var body: some View {
        Form {
            Section(l10n.string("pref_header_general")) {
                Picker(l10n.string("general_theme_title"), selection: $prefs.generalTheme) {
                    Text(l10n.string("follow_system")).tag(ThemeMode.auto)
                    Text(l10n.string("clearly_white")).tag(ThemeMode.light)
                    Text(l10n.string("kinda_dark")).tag(ThemeMode.dark)
                }

                Toggle(l10n.string("black_theme_name"), isOn: $prefs.isBlackTheme)
                    .tint(theme.accent)

                Toggle("Material You", isOn: $prefs.isMaterialYou)
                    .tint(theme.accent)

                Button {
                    showingFontPicker = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.string("pref_title_custom_font", fallback: "Custom font"))
                                .foregroundColor(theme.textPrimary)
                            Text(fontManager.customFontDisplayName.isEmpty ? l10n.string("system_default") : fontManager.customFontDisplayName)
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "textformat")
                            .foregroundColor(theme.accent)
                    }
                }

                if prefs.isCustomFont || fontManager.customPostScriptName != nil {
                    Button(role: .destructive) {
                        fontManager.reset()
                    } label: {
                        Text(l10n.string("pref_title_reset_custom_font", fallback: "Restore default font"))
                    }
                }

                if let err = fontError {
                    Text(err).font(.caption).foregroundColor(.red)
                }
            }

            Section(l10n.string("colors")) {
                // 16 Accent color swatches
                let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 8)
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(MetroColorPalette.accentColors, id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 30, height: 30)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary, lineWidth: prefs.accentColorHex == hex ? 2.5 : 0)
                            )
                            .onTapGesture {
                                prefs.accentColorHex = hex
                            }
                    }
                }
                .padding(.vertical, 6)
                .disabled(prefs.isMaterialYou)
                .opacity(prefs.isMaterialYou ? 0.45 : 1.0)

                Toggle(l10n.string("pref_title_desaturated_color"), isOn: $prefs.isDesaturatedColor)
                    .tint(theme.accent)
                    .disabled(prefs.isMaterialYou)

                Toggle(l10n.string("colored_app"), isOn: $prefs.isAdaptiveColorApp)
                    .tint(theme.accent)
                    .disabled(!prefs.nowPlayingScreen.supportsAdaptiveAppColor)
            }
        }
        .navigationTitle(l10n.string("look_and_feel"))
        .sheet(isPresented: $showingFontPicker) {
            DocumentPickerView(contentTypes: [.font, .item], allowsMultipleSelection: false) { urls in
                guard let url = urls.first else { return }
                do {
                    _ = try fontManager.importFont(from: url)
                    fontError = nil
                } catch {
                    fontError = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 2. Now Playing Settings (`NowPlayingSettingsFragment` — All 21 Themes)

struct NowPlayingSettingsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors

    var body: some View {
        Form {
            Section(l10n.string("pref_title_now_playing_screen_appearance")) {
                Picker(l10n.string("pref_title_now_playing_screen_appearance"), selection: $prefs.nowPlayingScreen) {
                    ForEach(NowPlayingScreen.allCases) { screen in
                        Text(l10n.string(screen.titleKey, fallback: screen.fallbackTitle)).tag(screen)
                    }
                }
                Toggle(l10n.string("pref_title_extra_song_info"), isOn: $prefs.isExtraSongInfo).tint(theme.accent)
                Toggle(l10n.string("pref_title_snowfall", fallback: "Snowfall effect"), isOn: $prefs.isSnowfall).tint(theme.accent)
                Picker(l10n.string("pref_title_lyrics_type"), selection: $prefs.lyricsDisplayType) {
                    Text(l10n.string("replace_cover", fallback: "Replace cover")).tag(LyricsDisplayType.replaceCover)
                    Text(l10n.string("over_cover", fallback: "Over cover")).tag(LyricsDisplayType.overCover)
                }
                Toggle(l10n.string("pref_title_screen_on_lyrics"), isOn: $prefs.isScreenOnLyrics).tint(theme.accent)
                Toggle(l10n.string("pref_title_circle_button"), isOn: $prefs.isCirclePlayButton).tint(theme.accent)
                Toggle(l10n.string("pref_title_swipe_anywhere_now_playing"), isOn: $prefs.isSwipeAnywhereNowPlaying).tint(theme.accent)
            }

            Section(l10n.string("pref_header_album")) {
                Picker(l10n.string("pref_title_album_cover_style"), selection: $prefs.albumCoverStyle) {
                    ForEach(AlbumCoverStyle.allCases) { style in
                        Text(l10n.string(style.titleKey, fallback: "\(style)")).tag(style)
                    }
                }
                Picker(l10n.string("pref_title_album_cover_transform"), selection: $prefs.albumCoverTransform) {
                    ForEach(AlbumCoverTransform.allCases) { tr in
                        Text(tr.displayName).tag(tr)
                    }
                }
                Toggle(l10n.string("carousal_effect_on_now_playing_screen"), isOn: $prefs.isCarouselEffect).tint(theme.accent)
            }

            Section(l10n.string("pref_header_controls")) {
                Toggle(l10n.string("pref_title_swipe_to_dismiss"), isOn: $prefs.isSwipeToDismiss).tint(theme.accent)
                Toggle(l10n.string("pref_title_extra_controls"), isOn: $prefs.isExtraControls).tint(theme.accent)
                Toggle(l10n.string("pref_title_toggle_volume"), isOn: $prefs.isVolumeControlsVisible).tint(theme.accent)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(l10n.string("pref_blur_amount_title"))
                        Spacer()
                        Text("\(Int(prefs.blurAmount))").foregroundColor(theme.accent)
                    }
                    Slider(value: $prefs.blurAmount, in: 0...25, step: 1).tint(theme.accent)
                }
            }
        }
        .navigationTitle(l10n.string("now_playing"))
    }
}

// MARK: - 3. Personalize Settings (`PersonalizeSettingsFragment` + Library Tabs Reorder)

struct PersonalizeSettingsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors

    var body: some View {
        Form {
            Section(l10n.string("for_you")) {
                Picker(l10n.string("pref_title_home_artist_grid_style"), selection: $prefs.homeArtistGridStyle) {
                    Text(l10n.string("circular")).tag(HomeGridStyle.circular)
                    Text(l10n.string("card")).tag(HomeGridStyle.card)
                    Text(l10n.string("grid_normal")).tag(HomeGridStyle.cardSquare)
                }
                Picker(l10n.string("pref_title_home_album_grid_style"), selection: $prefs.homeAlbumGridStyle) {
                    Text(l10n.string("circular")).tag(HomeGridStyle.circular)
                    Text(l10n.string("card")).tag(HomeGridStyle.card)
                    Text(l10n.string("grid_normal")).tag(HomeGridStyle.cardSquare)
                }
                Toggle(l10n.string("pref_title_home_banner"), isOn: $prefs.isHomeBanner).tint(theme.accent)
                Toggle(l10n.string("pref_title_suggestions"), isOn: $prefs.showHomeSuggestions)
                    .tint(theme.accent)
                    .onChange(of: prefs.showHomeSuggestions) { _ in library.refreshSuggestionsAndHome() }
                Toggle(l10n.string("pref_title_pause_history"), isOn: $prefs.pauseHistory).tint(theme.accent)
            }

            Section(l10n.string("pref_header_library")) {
                NavigationLink(l10n.string("library_categories")) {
                    LibraryTabsOrderView(theme: theme)
                }
                Toggle(l10n.string("pref_title_remember_tab"), isOn: $prefs.rememberLastTab).tint(theme.accent)
                Picker(l10n.string("pref_title_tab_text_mode"), selection: $prefs.tabTitleMode) {
                    Text("Auto").tag(TabTitleMode.auto)
                    Text("Labeled").tag(TabTitleMode.labeled)
                    Text("Selected").tag(TabTitleMode.selected)
                    Text("Unlabeled").tag(TabTitleMode.unlabeled)
                }
                Picker(l10n.string("pref_title_appbar_mode"), selection: $prefs.appBarMode) {
                    Text("Expanded").tag(AppBarMode.collapsing)
                    Text("Compact").tag(AppBarMode.simple)
                }
            }

            Section(l10n.string("window", fallback: "Window")) {
                Toggle(l10n.string("pref_title_toggle_full_screen"), isOn: $prefs.isFullScreenMode).tint(theme.accent)
            }
        }
        .navigationTitle(l10n.string("personalize"))
    }
}

struct LibraryTabsOrderView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors
    @State private var editMode: EditMode = .active

    var body: some View {
        List {
            ForEach(prefs.libraryCategories) { item in
                HStack {
                    Image(systemName: item.category.systemImage)
                        .foregroundColor(theme.accent)
                        .frame(width: 24)
                    Text(l10n.string(item.category.titleKey))
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { item.visible },
                        set: { newVal in
                            let currentVisible = prefs.libraryCategories.filter(\.visible).count
                            if newVal && currentVisible >= 5 { return }
                            if !newVal && currentVisible <= 1 { return }
                            if let idx = prefs.libraryCategories.firstIndex(where: { $0.id == item.id }) {
                                prefs.libraryCategories[idx].visible = newVal
                            }
                        }
                    ))
                    .labelsHidden()
                    .tint(theme.accent)
                }
            }
            .onMove { src, dst in
                prefs.libraryCategories.move(fromOffsets: src, toOffset: dst)
            }
        }
        .environment(\.editMode, $editMode)
        .navigationTitle(l10n.string("library_categories"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(l10n.string("reset_action")) {
                    prefs.libraryCategories = CategoryConfigItem.defaultCategories
                }
            }
        }
    }
}

// MARK: - 4. Images Settings

struct ImagesSettingsView: View {
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors
    @State private var cleared = false

    var body: some View {
        Form {
            Section {
                Button(l10n.string("action_clear", fallback: "Clear artwork cache")) {
                    ArtworkPaletteExtractor.shared.invalidateCache(for: "")
                    cleared = true
                }
                if cleared {
                    Text("Cache cleared").font(.caption).foregroundColor(theme.accent)
                }
            }
        }
        .navigationTitle(l10n.string("images"))
    }
}

// MARK: - 5. Audio Settings (`AudioSettings.kt`)

struct AudioSettingsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors

    @State private var showingEQ = false
    @State private var showingSpeed = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading) {
                    HStack {
                        Text(l10n.string("pref_title_audio_fade"))
                        Spacer()
                        Text(prefs.audioFadeDurationMs == 0 ? "Off" : "\(prefs.audioFadeDurationMs) ms")
                            .foregroundColor(theme.accent)
                    }
                    Slider(
                        value: Binding(get: { Double(prefs.audioFadeDurationMs) }, set: { prefs.audioFadeDurationMs = Int($0) }),
                        in: 0...1000,
                        step: 100
                    )
                    .tint(theme.accent)
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text(l10n.string("pref_title_cross_fade"))
                        Spacer()
                        Text(prefs.crossFadeDurationSec == 0 ? "Off" : "\(prefs.crossFadeDurationSec) s")
                            .foregroundColor(theme.accent)
                    }
                    Slider(
                        value: Binding(get: { Double(prefs.crossFadeDurationSec) }, set: { prefs.crossFadeDurationSec = Int($0) }),
                        in: 0...12,
                        step: 1
                    )
                    .tint(theme.accent)
                }

                Toggle(l10n.string("pref_title_gapless_playback"), isOn: $prefs.isGaplessPlayback).tint(theme.accent)
                Toggle(l10n.string("pref_title_resume_long_tracks", fallback: "Resume long tracks"), isOn: $prefs.resumeLongTracks).tint(theme.accent)

                Picker(l10n.string("pref_title_replay_gain", fallback: "ReplayGain"), selection: $prefs.replayGainMode) {
                    Text("Off").tag(ReplayGainMode.off)
                    Text("Track").tag(ReplayGainMode.track)
                    Text("Album").tag(ReplayGainMode.album)
                }
                .onChange(of: prefs.replayGainMode) { _ in playback.applyAudioSettings() }

                Button { showingEQ = true } label: {
                    HStack {
                        Text(l10n.string("equalizer")).foregroundColor(theme.textPrimary)
                        Spacer()
                        Text(prefs.equalizerEnabled ? "ON" : "OFF").font(.caption).foregroundColor(theme.accent)
                    }
                }

                Button { showingSpeed = true } label: {
                    HStack {
                        Text(l10n.string("playback_settings", fallback: "Playback speed")).foregroundColor(theme.textPrimary)
                        Spacer()
                        Text(String(format: "%.2fx", prefs.playbackSpeed)).font(.caption).foregroundColor(theme.accent)
                    }
                }
            }
        }
        .navigationTitle(l10n.string("audio"))
        .sheet(isPresented: $showingEQ) {
            EqualizerDialog(theme: theme)
                .environmentObject(playback)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
        .sheet(isPresented: $showingSpeed) {
            PlaybackSpeedDialog(theme: theme)
                .environmentObject(playback)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
    }
}

// MARK: - 6. Other / Library & Data Settings (`OtherSettingsFragment.kt`)

struct OtherLibrarySettingsView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @ObservedObject private var hiddenStore = HiddenSongsStore.shared
    let theme: MetroThemeColors

    @State private var blacklistPaths: [String] = []
    @State private var showingImporter = false

    var body: some View {
        Form {
            Section(l10n.string("music_sources_title")) {
                Toggle(l10n.string("source_itunes"), isOn: $prefs.iTunesSourceEnabled)
                    .tint(theme.accent)
                    .onChange(of: prefs.iTunesSourceEnabled) { enabled in
                        if enabled {
                            LibraryScanner.shared.requestITunesAuthorization { status in
                                if status != .authorized { prefs.iTunesSourceEnabled = false }
                                library.rescan()
                            }
                        } else {
                            library.rescan()
                        }
                    }

                Toggle(l10n.string("source_documents"), isOn: $prefs.documentsSourceEnabled)
                    .tint(theme.accent)
                    .onChange(of: prefs.documentsSourceEnabled) { _ in library.rescan() }

                Button(l10n.string("welcome_import_files_button")) {
                    showingImporter = true
                }
                .foregroundColor(theme.accent)

                Button(l10n.string("rescan_library")) {
                    library.rescan()
                }
                .foregroundColor(theme.accent)
            }

            Section(l10n.string("blacklist")) {
                if blacklistPaths.isEmpty {
                    Text(l10n.string("empty")).foregroundColor(theme.textSecondary)
                } else {
                    ForEach(blacklistPaths, id: \.self) { path in
                        HStack {
                            Text(path).font(.subheadline)
                            Spacer()
                            Button(role: .destructive) {
                                MetroDatabase.shared.removeBlacklistPath(path)
                                blacklistPaths = MetroDatabase.shared.fetchBlacklistPaths()
                                library.rescan()
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                    Button(role: .destructive) {
                        MetroDatabase.shared.clearBlacklist()
                        blacklistPaths = []
                        library.rescan()
                    } label: {
                        Text(l10n.string("clear_blacklist"))
                    }
                }
            }

            Section(l10n.string("pref_title_hidden_songs", fallback: "Hidden songs")) {
                if hiddenStore.hiddenRecords.isEmpty {
                    Text(l10n.string("empty")).foregroundColor(theme.textSecondary)
                } else {
                    ForEach(hiddenStore.hiddenRecords) { rec in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(rec.title).font(.subheadline)
                                Text(rec.artist).font(.caption).foregroundColor(theme.textSecondary)
                            }
                            Spacer()
                            Button(l10n.string("restore", fallback: "Restore")) {
                                hiddenStore.restore(songId: rec.songId)
                            }
                            .foregroundColor(theme.accent)
                        }
                    }
                    Button(l10n.string("restore_all", fallback: "Restore all")) {
                        hiddenStore.restoreAll()
                    }
                    .foregroundColor(theme.accent)
                }
            }

            Section(l10n.string("pref_header_playlists")) {
                Picker(l10n.string("pref_title_last_added_interval"), selection: $prefs.lastAddedInterval) {
                    Text(l10n.string("today")).tag(LastAddedInterval.today)
                    Text(l10n.string("this_week")).tag(LastAddedInterval.thisWeek)
                    Text(l10n.string("this_month")).tag(LastAddedInterval.thisMonth)
                    Text(l10n.string("past_three_months")).tag(LastAddedInterval.pastThreeMonths)
                    Text(l10n.string("this_year")).tag(LastAddedInterval.thisYear)
                }
            }

            Section(l10n.string("pref_header_advanced")) {
                VStack(alignment: .leading) {
                    HStack {
                        Text(l10n.string("pref_filter_song_title"))
                        Spacer()
                        Text("\(prefs.filterSongSeconds) s").foregroundColor(theme.accent)
                    }
                    Slider(
                        value: Binding(get: { Double(prefs.filterSongSeconds) }, set: { prefs.filterSongSeconds = Int($0) }),
                        in: 0...60,
                        step: 5
                    )
                    .tint(theme.accent)
                    .onChange(of: prefs.filterSongSeconds) { _ in library.rescan() }
                }

                Toggle(l10n.string("pref_keep_screen_on_title"), isOn: $prefs.keepScreenOn).tint(theme.accent)

                Picker(l10n.string("pref_language_name"), selection: $l10n.languageCode) {
                    Text(l10n.string("system_default")).tag("auto")
                    Text("English").tag("en")
                    Text("Tiếng Việt").tag("vi")
                }
            }
        }
        .navigationTitle(l10n.string("others"))
        .onAppear { blacklistPaths = MetroDatabase.shared.fetchBlacklistPaths() }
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
}

// MARK: - 7. Backup & Restore Settings (`BackupFragment` + `RestoreActivity`)

struct BackupRestoreSettingsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors

    @State private var backups: [URL] = []
    @State private var backupName: String = ""
    @State private var statusMessage: String?
    @State private var shareURL: URL?
    @State private var restoreTargetURL: URL?
    @State private var selectedRestoreContents: Set<BackupContent> = Set(BackupContent.allCases)
    @State private var showingImportPicker = false

    var body: some View {
        Form {
            Section(l10n.string("create_new_backup")) {
                TextField(BackupManager.defaultBackupName(), text: $backupName)
                Button {
                    do {
                        let url = try BackupManager.createBackup(
                            name: backupName.isEmpty ? BackupManager.defaultBackupName() : backupName,
                            library: library,
                            playback: playback
                        )
                        backupName = ""
                        backups = BackupManager.listBackups()
                        statusMessage = "Saved: \(url.lastPathComponent)"
                    } catch {
                        statusMessage = error.localizedDescription
                    }
                } label: {
                    Label(l10n.string("create_new_backup"), systemImage: "plus.circle.fill")
                        .foregroundColor(theme.accent)
                }

                Button {
                    showingImportPicker = true
                } label: {
                    Label(l10n.string("restore_default", fallback: "Import .rmbak file"), systemImage: "square.and.arrow.down")
                        .foregroundColor(theme.accent)
                }

                if let msg = statusMessage {
                    Text(msg).font(.caption).foregroundColor(theme.textSecondary)
                }
            }

            Section(l10n.string("backups")) {
                if backups.isEmpty {
                    Text(l10n.string("empty")).foregroundColor(theme.textSecondary)
                } else {
                    ForEach(backups, id: \.path) { url in
                        HStack {
                            Text(url.deletingPathExtension().lastPathComponent)
                                .lineLimit(1)
                            Spacer()
                            Button { restoreTargetURL = url } label: {
                                Image(systemName: "arrow.counterclockwise")
                                    .foregroundColor(theme.accent)
                            }
                            .buttonStyle(.borderless)

                            Button { shareURL = url } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .foregroundColor(theme.textSecondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            try? FileManager.default.removeItem(at: backups[idx])
                        }
                        backups = BackupManager.listBackups()
                    }
                }
            }
        }
        .navigationTitle(l10n.string("backup_restore_title"))
        .onAppear { backups = BackupManager.listBackups() }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
            if let u = shareURL { ActivityShareSheet(items: [u]) }
        }
        .sheet(isPresented: $showingImportPicker) {
            DocumentPickerView(contentTypes: [.item], allowsMultipleSelection: false) { urls in
                if let u = urls.first { restoreTargetURL = u }
            }
        }
        .sheet(isPresented: Binding(get: { restoreTargetURL != nil }, set: { if !$0 { restoreTargetURL = nil } })) {
            if let target = restoreTargetURL {
                NavigationView {
                    List {
                        ForEach(BackupContent.allCases) { item in
                            Toggle(item.rawValue.capitalized, isOn: Binding(
                                get: { selectedRestoreContents.contains(item) },
                                set: { on in
                                    if on { selectedRestoreContents.insert(item) } else { selectedRestoreContents.remove(item) }
                                }
                            ))
                            .tint(theme.accent)
                        }
                    }
                    .navigationTitle(l10n.string("restore", fallback: "Restore"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button(l10n.string("cancel")) { restoreTargetURL = nil }
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button(l10n.string("restore", fallback: "Restore")) {
                                do {
                                    try BackupManager.restoreBackup(from: target, contents: selectedRestoreContents, library: library, playback: playback)
                                    statusMessage = "Restored successfully"
                                } catch {
                                    statusMessage = error.localizedDescription
                                }
                                restoreTargetURL = nil
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 8. About & HTML Changelog / License (`AboutFragment` + `WhatsNewFragment`)

struct AboutSettingsView: View {
    @EnvironmentObject var l10n: LocalizationManager
    let theme: MetroThemeColors

    @State private var showingChangelog = false
    @State private var showingLicense = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "music.note.house.fill")
                        .font(.system(size: 36))
                        .foregroundColor(theme.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Metro-iOS")
                            .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                        Text("v26.09.26 • Offline Material Music Player")
                            .font(CustomFontManager.shared.font(size: 13))
                            .foregroundColor(theme.textSecondary)
                    }
                }
                .padding(.vertical, 6)
            }

            Section {
                Button(l10n.string("whats_new")) { showingChangelog = true }
                    .foregroundColor(theme.textPrimary)
                Button(l10n.string("licenses")) { showingLicense = true }
                    .foregroundColor(theme.textPrimary)
                if let url = URL(string: "https://github.com/xvandatalt/Metro-iOS") {
                    Link("GitHub — xvandatalt/Metro-iOS", destination: url)
                }
            }
        }
        .navigationTitle(l10n.string("action_about"))
        .sheet(isPresented: $showingChangelog) {
            let fileName = l10n.resolvedLocaleCode == "vi" ? "retro-changelog-vi" : "retro-changelog"
            HTMLBundleSheetView(title: l10n.string("whats_new"), resourceName: fileName)
        }
        .sheet(isPresented: $showingLicense) {
            HTMLBundleSheetView(title: l10n.string("licenses"), resourceName: "license")
        }
    }
}

struct HTMLBundleSheetView: View {
    @Environment(\.presentationMode) var presentationMode
    let title: String
    let resourceName: String

    var body: some View {
        NavigationView {
            LocalHTMLWebView(resourceName: resourceName)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(L("close")) { presentationMode.wrappedValue.dismiss() }
                    }
                }
        }
    }
}

private struct LocalHTMLWebView: UIViewRepresentable {
    let resourceName: String
    func makeUIView(context: Context) -> WKWebView { WKWebView() }
    func updateUIView(_ webView: WKWebView, context: Context) {
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            webView.loadHTMLString(html, baseURL: url.deletingLastPathComponent())
        }
    }
}
