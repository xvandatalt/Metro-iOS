import SwiftUI

/// Routes `PreferencesStore.shared.nowPlayingScreen` across ALL 21 Now Playing themes.
struct PlayerContainerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager

    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        if let song = playback.currentSong {
            switch prefs.nowPlayingScreen {
            case .animatedGradient:
                AnimatedGradientPlayerView(song: song, theme: theme, actions: actions)
            case .youTubeMusic:
                YouTubeMusicPlayerView(song: song, theme: theme, actions: actions)
            case .spotify:
                SpotifyPlayerView(song: song, theme: theme, actions: actions)
            case .normal, .material, .plain, .simple, .md3:
                NormalMaterialPlainSimplePlayerView(screen: prefs.nowPlayingScreen, song: song, theme: theme, actions: actions)
            case .flat:
                FlatPlayerView(song: song, theme: theme, actions: actions)
            case .blur:
                BlurPlayerView(song: song, isCardVariant: false, theme: theme, actions: actions)
            case .blurCard:
                BlurPlayerView(song: song, isCardVariant: true, theme: theme, actions: actions)
            case .color:
                ColorPlayerView(song: song, theme: theme, actions: actions)
            case .full, .card, .fit, .adaptive:
                FullCardFitAdaptivePlayerView(screen: prefs.nowPlayingScreen, song: song, theme: theme, actions: actions)
            case .tiny:
                TinyPlayerView(song: song, theme: theme, actions: actions)
            case .circle:
                CirclePlayerView(song: song, theme: theme, actions: actions)
            case .peek:
                PeekPlayerView(song: song, theme: theme, actions: actions)
            case .classic, .gradient:
                ClassicGradientPlayerView(screen: prefs.nowPlayingScreen, song: song, theme: theme, actions: actions)
            }
        }
    }
}
