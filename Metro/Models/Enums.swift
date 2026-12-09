import Foundation

enum ThemeMode: String, CaseIterable, Codable, Identifiable {
    case light = "light"
    case dark = "dark"
    case black = "black"
    case auto = "auto"

    var id: String { rawValue }
}

enum MusicSource: String, CaseIterable, Codable, Hashable {
    case iTunes = "itunes"
    case sandbox = "sandbox"
}

enum NowPlayingScreen: Int, CaseIterable, Codable, Identifiable {
    case normal = 0
    case flat = 1
    case full = 2
    case plain = 3
    case blur = 4
    case color = 5
    case card = 6
    case tiny = 7
    case simple = 8
    case blurCard = 9
    case adaptive = 10
    case material = 11
    case fit = 12
    case peek = 14
    case circle = 15
    case classic = 16
    case gradient = 17
    case md3 = 18
    case animatedGradient = 19
    case youTubeMusic = 20
    case spotify = 21

    var id: Int { rawValue }

    var titleKey: String {
        switch self {
        case .normal: return "normal"
        case .flat: return "flat"
        case .full: return "full"
        case .plain: return "plain"
        case .blur: return "blur"
        case .color: return "color"
        case .card: return "card"
        case .tiny: return "tiny"
        case .simple: return "simple"
        case .blurCard: return "blur_card"
        case .adaptive: return "adaptive"
        case .material: return "material"
        case .fit: return "fit"
        case .peek: return "peek"
        case .circle: return "circle"
        case .classic: return "classic"
        case .gradient: return "gradient"
        case .md3: return "md3"
        case .animatedGradient: return "animated_gradient"
        case .youTubeMusic: return "youtube_music"
        case .spotify: return "spotify"
        }
    }

    var fallbackTitle: String {
        switch self {
        case .normal: return "Normal"
        case .flat: return "Flat"
        case .full: return "Full"
        case .plain: return "Plain"
        case .blur: return "Blur"
        case .color: return "Color"
        case .card: return "Card"
        case .tiny: return "Tiny"
        case .simple: return "Simple"
        case .blurCard: return "Blur Card"
        case .adaptive: return "Adaptive"
        case .material: return "Material"
        case .fit: return "Fit"
        case .peek: return "Peek"
        case .circle: return "Circle"
        case .classic: return "Classic"
        case .gradient: return "Gradient"
        case .md3: return "MD3"
        case .animatedGradient: return "Animated gradient"
        case .youTubeMusic: return "YouTube Music style"
        case .spotify: return "Spotify style"
        }
    }

    var defaultCoverStyle: AlbumCoverStyle? {
        switch self {
        case .normal, .plain, .blur, .color, .simple, .material, .peek, .md3,
             .animatedGradient, .youTubeMusic, .spotify:
            return .normal
        case .flat:
            return .flat
        case .full, .card, .fit, .classic, .gradient:
            return .full
        case .blurCard:
            return .card
        case .adaptive:
            return .fullCard
        case .tiny, .circle:
            return nil
        }
    }

    var supportsInlineCoverLyrics: Bool {
        switch self {
        case .animatedGradient, .blur, .classic, .color, .flat, .material, .md3, .normal, .plain, .simple:
            return true
        default:
            return false
        }
    }

    var supportsAdaptiveAppColor: Bool {
        self == .normal || self == .material || self == .flat
    }
}

enum AlbumCoverStyle: Int, CaseIterable, Codable, Identifiable {
    case normal = 0
    case flat = 1
    case circle = 2
    case card = 3
    case full = 4
    case fullCard = 5

    var id: Int { rawValue }

    var titleKey: String {
        switch self {
        case .normal: return "normal"
        case .flat: return "flat"
        case .circle: return "circular"
        case .card: return "card"
        case .full: return "full"
        case .fullCard: return "full_card"
        }
    }
}

enum AlbumCoverTransform: Int, CaseIterable, Codable, Identifiable {
    case normal = 0
    case cascading = 1
    case depth = 2
    case horizontalFlip = 3
    case verticalFlip = 4
    case hinge = 5
    case stack = 6
    case simple = 7

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .normal: return "Normal"
        case .cascading: return "Cascading"
        case .depth: return "Depth"
        case .horizontalFlip: return "Horizontal flip"
        case .verticalFlip: return "Vertical flip"
        case .hinge: return "Hinge"
        case .stack: return "Stack"
        case .simple: return "Simple"
        }
    }
}

enum GridStyle: Int, CaseIterable, Codable, Identifiable {
    case grid = 0
    case card = 1
    case coloredCard = 2
    case circular = 3
    case image = 4
    case gradientImage = 5

    var id: Int { rawValue }

    var titleKey: String {
        switch self {
        case .grid: return "grid_normal"
        case .card: return "grid_card"
        case .coloredCard: return "grid_colored_card"
        case .circular: return "grid_circular"
        case .image: return "grid_image"
        case .gradientImage: return "grid_gradient_image"
        }
    }
}

enum HomeGridStyle: Int, CaseIterable, Codable, Identifiable {
    case circular = 0
    case cardColor = 1
    case card = 2
    case tinyCard = 3
    case cardSquare = 4

    var id: Int { rawValue }
}

enum LibraryCategory: String, CaseIterable, Codable, Identifiable, Hashable {
    case home = "home"
    case songs = "songs"
    case albums = "albums"
    case artists = "artists"
    case playlists = "playlists"
    case genres = "genres"
    case folders = "folders"
    case search = "search"

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .home: return "for_you"
        case .songs: return "songs"
        case .albums: return "albums"
        case .artists: return "artists"
        case .playlists: return "playlists"
        case .genres: return "genres"
        case .folders: return "folders"
        case .search: return "action_search"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .songs: return "music.note"
        case .albums: return "square.stack.fill"
        case .artists: return "music.mic"
        case .playlists: return "music.note.list"
        case .genres: return "guitars.fill"
        case .folders: return "folder.fill"
        case .search: return "magnifyingglass"
        }
    }
}

struct CategoryConfigItem: Codable, Identifiable, Equatable {
    var category: LibraryCategory
    var visible: Bool

    var id: String { category.rawValue }

    static let defaultCategories: [CategoryConfigItem] = [
        CategoryConfigItem(category: .home, visible: true),
        CategoryConfigItem(category: .songs, visible: true),
        CategoryConfigItem(category: .albums, visible: true),
        CategoryConfigItem(category: .artists, visible: true),
        CategoryConfigItem(category: .playlists, visible: true),
        CategoryConfigItem(category: .genres, visible: false),
        CategoryConfigItem(category: .folders, visible: false),
        CategoryConfigItem(category: .search, visible: false)
    ]
}

enum TabTitleMode: Int, CaseIterable, Codable, Identifiable {
    case auto = 0
    case labeled = 1
    case selected = 2
    case unlabeled = 3

    var id: Int { rawValue }
}

enum AppBarMode: Int, CaseIterable, Codable, Identifiable {
    case collapsing = 0
    case simple = 1

    var id: Int { rawValue }
}

enum LyricsDisplayType: Int, CaseIterable, Codable, Identifiable {
    case replaceCover = 0
    case overCover = 1

    var id: Int { rawValue }
}

enum ReplayGainMode: String, CaseIterable, Codable, Identifiable {
    case off = "off"
    case track = "track"
    case album = "album"

    var id: String { rawValue }
}

enum RepeatMode: Int, Codable {
    case none = 0
    case all = 1
    case one = 2

    var next: RepeatMode {
        switch self {
        case .none: return .all
        case .all: return .one
        case .one: return .none
        }
    }
}

enum ShuffleMode: Int, Codable {
    case off = 0
    case on = 1
}

enum LastAddedInterval: String, CaseIterable, Codable, Identifiable {
    case today = "today"
    case thisWeek = "this_week"
    case pastSevenDays = "past_seven_days"
    case thisMonth = "this_month"
    case pastThreeMonths = "past_three_months"
    case thisYear = "this_year"

    var id: String { rawValue }

    func cutoffDate(from now: Date = Date()) -> Date {
        let cal = Calendar.current
        switch self {
        case .today:
            return cal.startOfDay(for: now)
        case .thisWeek:
            return cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now.addingTimeInterval(-7 * 86400)
        case .pastSevenDays:
            return now.addingTimeInterval(-7 * 86400)
        case .thisMonth:
            return cal.date(byAdding: .month, value: -1, to: now) ?? now.addingTimeInterval(-30 * 86400)
        case .pastThreeMonths:
            return cal.date(byAdding: .month, value: -3, to: now) ?? now.addingTimeInterval(-90 * 86400)
        case .thisYear:
            return cal.date(byAdding: .year, value: -1, to: now) ?? now.addingTimeInterval(-365 * 86400)
        }
    }
}

enum SongSortOrder: String, CaseIterable, Codable, Identifiable {
    case defaultOrder = "default"
    case aToZ = "a_z"
    case zToA = "z_a"
    case artist = "artist"
    case albumArtist = "album_artist"
    case album = "album"
    case year = "year"
    case duration = "duration"
    case dateAdded = "date_added"
    case dateModified = "date_modified"
    case composer = "composer"

    var id: String { rawValue }
}

enum AlbumSortOrder: String, CaseIterable, Codable, Identifiable {
    case aToZ = "a_z"
    case zToA = "z_a"
    case artist = "artist"
    case year = "year"
    case numberOfSongs = "song_count"

    var id: String { rawValue }
}

enum ArtistSortOrder: String, CaseIterable, Codable, Identifiable {
    case aToZ = "a_z"
    case zToA = "z_a"

    var id: String { rawValue }
}

enum PlaylistSortOrder: String, CaseIterable, Codable, Identifiable {
    case aToZ = "a_z"
    case zToA = "z_a"
    case songCountAsc = "song_count_asc"
    case songCountDesc = "song_count_desc"

    var id: String { rawValue }
}

enum DetailSongSortOrder: String, CaseIterable, Codable, Identifiable {
    case trackNumber = "track"
    case aToZ = "a_z"
    case zToA = "z_a"
    case album = "album"
    case year = "year"
    case duration = "duration"

    var id: String { rawValue }
}

enum SearchFilter: String, CaseIterable, Identifiable {
    case all
    case songs
    case artists
    case albums
    case albumArtists
    case genres
    case playlists

    var id: String { rawValue }
}

enum DetailListType: Int, Hashable, Identifiable {
    case history = 1
    case lastAdded = 2
    case topPlayed = 3
    case topArtists = 4
    case recentArtists = 5
    case topAlbums = 6
    case recentAlbums = 7
    case favorites = 8

    var id: Int { rawValue }
}

enum BackupContent: String, CaseIterable, Codable, Identifiable, Hashable {
    case playlists
    case settings
    case userImages
    case customArtistImages
    case libraryData

    var id: String { rawValue }
}
