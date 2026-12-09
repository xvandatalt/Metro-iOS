import Foundation
import Combine

final class PreferencesStore: ObservableObject {
    static let shared = PreferencesStore()
    private let defaults = UserDefaults.standard

    // MARK: - Welcome & Dual Music Sources (iOS 15)
    @Published var hasCompletedWelcome: Bool { didSet { defaults.set(hasCompletedWelcome, forKey: "has_completed_welcome") } }
    @Published var iTunesSourceEnabled: Bool { didSet { defaults.set(iTunesSourceEnabled, forKey: "source_itunes_enabled") } }
    @Published var documentsSourceEnabled: Bool { didSet { defaults.set(documentsSourceEnabled, forKey: "source_documents_enabled") } }

    // MARK: - Appearance & Colors
    @Published var generalTheme: ThemeMode { didSet { defaults.set(generalTheme.rawValue, forKey: "general_theme") } }
    @Published var isBlackTheme: Bool { didSet { defaults.set(isBlackTheme, forKey: "black_theme") } }
    @Published var isMaterialYou: Bool { didSet { defaults.set(isMaterialYou, forKey: "material_you") } }
    @Published var accentColorHex: UInt32 { didSet { defaults.set(Int(accentColorHex), forKey: "accent_color") } }
    @Published var isDesaturatedColor: Bool { didSet { defaults.set(isDesaturatedColor, forKey: "desaturated_color") } }
    @Published var isAdaptiveColorApp: Bool { didSet { defaults.set(isAdaptiveColorApp, forKey: "adaptive_color_app") } }
    @Published var isCustomFont: Bool { didSet { defaults.set(isCustomFont, forKey: "custom_font") } }
    @Published var customFontName: String { didSet { defaults.set(customFontName, forKey: "custom_font_name") } }

    // MARK: - Now Playing
    @Published var nowPlayingScreen: NowPlayingScreen {
        didSet {
            defaults.set(nowPlayingScreen.rawValue, forKey: "now_playing_screen_id")
            if let defaultCover = nowPlayingScreen.defaultCoverStyle {
                albumCoverStyle = defaultCover
            }
        }
    }
    @Published var albumCoverStyle: AlbumCoverStyle { didSet { defaults.set(albumCoverStyle.rawValue, forKey: "album_cover_style_id") } }
    @Published var albumCoverTransform: AlbumCoverTransform { didSet { defaults.set(albumCoverTransform.rawValue, forKey: "album_cover_transform") } }
    @Published var isCarouselEffect: Bool { didSet { defaults.set(isCarouselEffect, forKey: "carousel_effect") } }
    @Published var isExtraSongInfo: Bool { didSet { defaults.set(isExtraSongInfo, forKey: "extra_song_info") } }
    @Published var isSnowfall: Bool { didSet { defaults.set(isSnowfall, forKey: "snowfall") } }
    @Published var showLyrics: Bool { didSet { defaults.set(showLyrics, forKey: "show_lyrics") } }
    @Published var lyricsDisplayType: LyricsDisplayType { didSet { defaults.set(lyricsDisplayType.rawValue, forKey: "lyrics_type") } }
    @Published var isScreenOnLyrics: Bool { didSet { defaults.set(isScreenOnLyrics, forKey: "screen_on_lyrics") } }
    @Published var isCirclePlayButton: Bool { didSet { defaults.set(isCirclePlayButton, forKey: "circle_play_button") } }
    @Published var isSwipeAnywhereNowPlaying: Bool { didSet { defaults.set(isSwipeAnywhereNowPlaying, forKey: "swipe_anywhere_now_playing") } }
    @Published var isSwipeToDismiss: Bool { didSet { defaults.set(isSwipeToDismiss, forKey: "swipe_to_dismiss") } }
    @Published var isExtraControls: Bool { didSet { defaults.set(isExtraControls, forKey: "toggle_add_controls") } }
    @Published var isVolumeControlsVisible: Bool { didSet { defaults.set(isVolumeControlsVisible, forKey: "toggle_volume") } }
    @Published var blurAmount: Double { didSet { defaults.set(blurAmount, forKey: "new_blur_amount") } }

    // MARK: - Personalize & Home
    @Published var userName: String { didSet { defaults.set(userName, forKey: "user_name") } }
    @Published var homeArtistGridStyle: HomeGridStyle { didSet { defaults.set(homeArtistGridStyle.rawValue, forKey: "home_artist_grid_style") } }
    @Published var homeAlbumGridStyle: HomeGridStyle { didSet { defaults.set(homeAlbumGridStyle.rawValue, forKey: "home_album_grid_style") } }
    @Published var isHomeBanner: Bool { didSet { defaults.set(isHomeBanner, forKey: "toggle_home_banner") } }
    @Published var showHomeSuggestions: Bool { didSet { defaults.set(showHomeSuggestions, forKey: "toggle_suggestions") } }
    @Published var pauseHistory: Bool { didSet { defaults.set(pauseHistory, forKey: "pause_history") } }
    @Published var libraryCategories: [CategoryConfigItem] {
        didSet {
            if let data = try? JSONEncoder().encode(libraryCategories) {
                defaults.set(data, forKey: "library_categories")
            }
        }
    }
    @Published var rememberLastTab: Bool { didSet { defaults.set(rememberLastTab, forKey: "remember_last_tab") } }
    @Published var lastUsedTab: LibraryCategory { didSet { defaults.set(lastUsedTab.rawValue, forKey: "last_used_tab") } }
    @Published var tabTitleMode: TabTitleMode { didSet { defaults.set(tabTitleMode.rawValue, forKey: "tab_text_mode") } }
    @Published var appBarMode: AppBarMode { didSet { defaults.set(appBarMode.rawValue, forKey: "appbar_mode") } }
    @Published var isFullScreenMode: Bool { didSet { defaults.set(isFullScreenMode, forKey: "toggle_full_screen") } }

    // MARK: - Grid & Sort
    @Published var songGridSize: Int { didSet { defaults.set(songGridSize, forKey: "song_grid_size") } }
    @Published var albumGridSize: Int { didSet { defaults.set(albumGridSize, forKey: "album_grid_size") } }
    @Published var artistGridSize: Int { didSet { defaults.set(artistGridSize, forKey: "artist_grid_size") } }
    @Published var playlistGridSize: Int { didSet { defaults.set(playlistGridSize, forKey: "playlist_grid_size") } }
    @Published var songGridStyle: GridStyle { didSet { defaults.set(songGridStyle.rawValue, forKey: "song_grid_style") } }
    @Published var albumGridStyle: GridStyle { didSet { defaults.set(albumGridStyle.rawValue, forKey: "album_grid_style_home") } }
    @Published var artistGridStyle: GridStyle { didSet { defaults.set(artistGridStyle.rawValue, forKey: "artist_grid_style_home") } }
    @Published var songSortOrder: SongSortOrder { didSet { defaults.set(songSortOrder.rawValue, forKey: "song_sort_order") } }
    @Published var albumSortOrder: AlbumSortOrder { didSet { defaults.set(albumSortOrder.rawValue, forKey: "album_sort_order") } }
    @Published var artistSortOrder: ArtistSortOrder { didSet { defaults.set(artistSortOrder.rawValue, forKey: "artist_sort_order") } }
    @Published var playlistSortOrder: PlaylistSortOrder { didSet { defaults.set(playlistSortOrder.rawValue, forKey: "playlist_sort_order") } }
    @Published var albumDetailSongSortOrder: DetailSongSortOrder { didSet { defaults.set(albumDetailSongSortOrder.rawValue, forKey: "album_detail_song_sort_order") } }
    @Published var artistDetailSongSortOrder: DetailSongSortOrder { didSet { defaults.set(artistDetailSongSortOrder.rawValue, forKey: "artist_detail_song_sort_order") } }
    @Published var albumArtistsOnly: Bool { didSet { defaults.set(albumArtistsOnly, forKey: "album_artists_only") } }

    // MARK: - Audio & Playback
    @Published var audioFadeDurationMs: Int { didSet { defaults.set(audioFadeDurationMs, forKey: "audio_fade_duration") } }
    @Published var crossFadeDurationSec: Int { didSet { defaults.set(crossFadeDurationSec, forKey: "cross_fade_duration") } }
    @Published var isGaplessPlayback: Bool { didSet { defaults.set(isGaplessPlayback, forKey: "gapless_playback") } }
    @Published var resumeLongTracks: Bool { didSet { defaults.set(resumeLongTracks, forKey: "resume_long_tracks") } }
    @Published var replayGainMode: ReplayGainMode { didSet { defaults.set(replayGainMode.rawValue, forKey: "replay_gain_mode") } }
    @Published var playbackSpeed: Float { didSet { defaults.set(playbackSpeed, forKey: "playback_speed") } }
    @Published var playbackPitch: Float { didSet { defaults.set(playbackPitch, forKey: "playback_pitch") } }
    @Published var equalizerEnabled: Bool { didSet { defaults.set(equalizerEnabled, forKey: "equalizer_enabled") } }
    @Published var equalizerBandsDb: [Float] { didSet { defaults.set(equalizerBandsDb, forKey: "equalizer_bands_db") } }
    @Published var lastSleepTimerMinutes: Int { didSet { defaults.set(lastSleepTimerMinutes, forKey: "last_sleep_timer_value") } }
    @Published var sleepTimerFinishLastSong: Bool { didSet { defaults.set(sleepTimerFinishLastSong, forKey: "sleep_timer_finish_song") } }

    // MARK: - Library Filters & Advanced
    @Published var filterSongSeconds: Int { didSet { defaults.set(filterSongSeconds, forKey: "filter_song") } }
    @Published var lastAddedInterval: LastAddedInterval { didSet { defaults.set(lastAddedInterval.rawValue, forKey: "last_added_interval") } }
    @Published var recentlyPlayedInterval: LastAddedInterval { didSet { defaults.set(recentlyPlayedInterval.rawValue, forKey: "recently_played_interval") } }
    @Published var pauseOnZeroVolume: Bool { didSet { defaults.set(pauseOnZeroVolume, forKey: "pause_on_zero_volume") } }
    @Published var keepScreenOn: Bool { didSet { defaults.set(keepScreenOn, forKey: "keep_screen_on") } }
    @Published var startDirectoryPath: String { didSet { defaults.set(startDirectoryPath, forKey: "start_directory") } }
    @Published var lastSeenChangelogVersion: String { didSet { defaults.set(lastSeenChangelogVersion, forKey: "last_changelog_version") } }

    private init() {
        hasCompletedWelcome = defaults.bool(forKey: "has_completed_welcome")
        iTunesSourceEnabled = defaults.bool(forKey: "source_itunes_enabled")
        documentsSourceEnabled = defaults.bool(forKey: "source_documents_enabled")

        generalTheme = ThemeMode(rawValue: defaults.string(forKey: "general_theme") ?? "auto") ?? .auto
        isBlackTheme = defaults.bool(forKey: "black_theme")
        isMaterialYou = defaults.object(forKey: "material_you") as? Bool ?? true
        let savedAccent = defaults.object(forKey: "accent_color") as? Int
        accentColorHex = savedAccent.map { UInt32($0 & 0xFFFFFF) } ?? MetroColorPalette.defaultAccentHex
        isDesaturatedColor = defaults.bool(forKey: "desaturated_color")
        isAdaptiveColorApp = defaults.bool(forKey: "adaptive_color_app")
        isCustomFont = defaults.bool(forKey: "custom_font")
        customFontName = defaults.string(forKey: "custom_font_name") ?? ""

        let npId = defaults.object(forKey: "now_playing_screen_id") as? Int ?? 0
        nowPlayingScreen = NowPlayingScreen(rawValue: npId) ?? .normal
        let csId = defaults.object(forKey: "album_cover_style_id") as? Int ?? 0
        albumCoverStyle = AlbumCoverStyle(rawValue: csId) ?? .normal
        let trId = defaults.object(forKey: "album_cover_transform") as? Int ?? 0
        albumCoverTransform = AlbumCoverTransform(rawValue: trId) ?? .normal
        isCarouselEffect = defaults.bool(forKey: "carousel_effect")
        isExtraSongInfo = defaults.bool(forKey: "extra_song_info")
        isSnowfall = defaults.bool(forKey: "snowfall")
        showLyrics = defaults.bool(forKey: "show_lyrics")
        lyricsDisplayType = LyricsDisplayType(rawValue: defaults.integer(forKey: "lyrics_type")) ?? .replaceCover
        isScreenOnLyrics = defaults.bool(forKey: "screen_on_lyrics")
        isCirclePlayButton = defaults.bool(forKey: "circle_play_button")
        isSwipeAnywhereNowPlaying = defaults.object(forKey: "swipe_anywhere_now_playing") as? Bool ?? true
        isSwipeToDismiss = defaults.object(forKey: "swipe_to_dismiss") as? Bool ?? true
        isExtraControls = defaults.bool(forKey: "toggle_add_controls")
        isVolumeControlsVisible = defaults.bool(forKey: "toggle_volume")
        blurAmount = defaults.object(forKey: "new_blur_amount") as? Double ?? 12.0

        userName = defaults.string(forKey: "user_name") ?? ""
        homeArtistGridStyle = HomeGridStyle(rawValue: defaults.integer(forKey: "home_artist_grid_style")) ?? .circular
        homeAlbumGridStyle = HomeGridStyle(rawValue: defaults.object(forKey: "home_album_grid_style") as? Int ?? 4) ?? .cardSquare
        isHomeBanner = defaults.bool(forKey: "toggle_home_banner")
        showHomeSuggestions = defaults.object(forKey: "toggle_suggestions") as? Bool ?? true
        pauseHistory = defaults.bool(forKey: "pause_history")
        if let data = defaults.data(forKey: "library_categories"),
           let decoded = try? JSONDecoder().decode([CategoryConfigItem].self, from: data),
           !decoded.isEmpty {
            libraryCategories = decoded
        } else {
            libraryCategories = CategoryConfigItem.defaultCategories
        }
        rememberLastTab = defaults.object(forKey: "remember_last_tab") as? Bool ?? true
        lastUsedTab = LibraryCategory(rawValue: defaults.string(forKey: "last_used_tab") ?? "home") ?? .home
        tabTitleMode = TabTitleMode(rawValue: defaults.integer(forKey: "tab_text_mode")) ?? .auto
        appBarMode = AppBarMode(rawValue: defaults.object(forKey: "appbar_mode") as? Int ?? 1) ?? .simple
        isFullScreenMode = defaults.bool(forKey: "toggle_full_screen")

        songGridSize = max(1, defaults.object(forKey: "song_grid_size") as? Int ?? 1)
        albumGridSize = max(1, defaults.object(forKey: "album_grid_size") as? Int ?? 2)
        artistGridSize = max(1, defaults.object(forKey: "artist_grid_size") as? Int ?? 2)
        playlistGridSize = max(1, defaults.object(forKey: "playlist_grid_size") as? Int ?? 2)
        songGridStyle = GridStyle(rawValue: defaults.integer(forKey: "song_grid_style")) ?? .grid
        albumGridStyle = GridStyle(rawValue: defaults.integer(forKey: "album_grid_style_home")) ?? .grid
        artistGridStyle = GridStyle(rawValue: defaults.object(forKey: "artist_grid_style_home") as? Int ?? 3) ?? .circular
        songSortOrder = SongSortOrder(rawValue: defaults.string(forKey: "song_sort_order") ?? "a_z") ?? .aToZ
        albumSortOrder = AlbumSortOrder(rawValue: defaults.string(forKey: "album_sort_order") ?? "a_z") ?? .aToZ
        artistSortOrder = ArtistSortOrder(rawValue: defaults.string(forKey: "artist_sort_order") ?? "a_z") ?? .aToZ
        playlistSortOrder = PlaylistSortOrder(rawValue: defaults.string(forKey: "playlist_sort_order") ?? "a_z") ?? .aToZ
        albumDetailSongSortOrder = DetailSongSortOrder(rawValue: defaults.string(forKey: "album_detail_song_sort_order") ?? "track") ?? .trackNumber
        artistDetailSongSortOrder = DetailSongSortOrder(rawValue: defaults.string(forKey: "artist_detail_song_sort_order") ?? "a_z") ?? .aToZ
        albumArtistsOnly = defaults.bool(forKey: "album_artists_only")

        audioFadeDurationMs = defaults.integer(forKey: "audio_fade_duration")
        crossFadeDurationSec = defaults.integer(forKey: "cross_fade_duration")
        isGaplessPlayback = defaults.bool(forKey: "gapless_playback")
        resumeLongTracks = defaults.object(forKey: "resume_long_tracks") as? Bool ?? true
        replayGainMode = ReplayGainMode(rawValue: defaults.string(forKey: "replay_gain_mode") ?? "off") ?? .off
        let spd = defaults.object(forKey: "playback_speed") as? Float ?? 1.0
        playbackSpeed = max(0.25, min(4.0, spd))
        let ptc = defaults.object(forKey: "playback_pitch") as? Float ?? 1.0
        playbackPitch = max(0.5, min(2.0, ptc))
        equalizerEnabled = defaults.bool(forKey: "equalizer_enabled")
        if let savedBands = defaults.array(forKey: "equalizer_bands_db") as? [Float], savedBands.count == 10 {
            equalizerBandsDb = savedBands
        } else {
            equalizerBandsDb = Array(repeating: 0.0, count: 10)
        }
        lastSleepTimerMinutes = max(1, defaults.object(forKey: "last_sleep_timer_value") as? Int ?? 30)
        sleepTimerFinishLastSong = defaults.bool(forKey: "sleep_timer_finish_song")

        filterSongSeconds = defaults.object(forKey: "filter_song") as? Int ?? 20
        lastAddedInterval = LastAddedInterval(rawValue: defaults.string(forKey: "last_added_interval") ?? "this_month") ?? .thisMonth
        recentlyPlayedInterval = LastAddedInterval(rawValue: defaults.string(forKey: "recently_played_interval") ?? "this_month") ?? .thisMonth
        pauseOnZeroVolume = defaults.bool(forKey: "pause_on_zero_volume")
        keepScreenOn = defaults.bool(forKey: "keep_screen_on")
        startDirectoryPath = defaults.string(forKey: "start_directory") ?? ""
        lastSeenChangelogVersion = defaults.string(forKey: "last_changelog_version") ?? ""
    }

    var visibleCategories: [LibraryCategory] {
        let vis = libraryCategories.filter(\.visible).map(\.category)
        return vis.isEmpty ? [.home] : Array(vis.prefix(5))
    }

    func exportSettingsDictionary() -> [String: Any] {
        let keys = [
            "general_theme", "black_theme", "material_you", "accent_color", "desaturated_color",
            "adaptive_color_app", "now_playing_screen_id", "album_cover_style_id", "album_cover_transform",
            "carousel_effect", "extra_song_info", "snowfall", "show_lyrics", "lyrics_type",
            "screen_on_lyrics", "circle_play_button", "swipe_anywhere_now_playing", "swipe_to_dismiss",
            "toggle_add_controls", "toggle_volume", "new_blur_amount", "user_name",
            "home_artist_grid_style", "home_album_grid_style", "toggle_home_banner", "toggle_suggestions",
            "pause_history", "remember_last_tab", "tab_text_mode", "appbar_mode", "toggle_full_screen",
            "song_grid_size", "album_grid_size", "artist_grid_size", "playlist_grid_size",
            "song_grid_style", "album_grid_style_home", "artist_grid_style_home",
            "audio_fade_duration", "cross_fade_duration", "gapless_playback", "resume_long_tracks",
            "replay_gain_mode", "playback_speed", "playback_pitch", "equalizer_enabled",
            "equalizer_bands_db", "filter_song", "last_added_interval", "language_name"
        ]
        var dict: [String: Any] = [:]
        for key in keys {
            if let val = defaults.object(forKey: key) {
                dict[key] = val
            }
        }
        return dict
    }

    func importSettingsDictionary(_ dict: [String: Any]) {
        for (key, value) in dict {
            defaults.set(value, forKey: key)
        }
    }
}
