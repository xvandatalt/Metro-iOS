import SwiftUI
import UIKit

// MARK: - 1. AnimatedGradient (`id=19`, Fork Signature Theme)
/// Exact port of `AnimatedAlbumGradientView.kt` + `AnimatedGradientPlayerFragment`:
/// 3 harmonized HSL colors (+0, +28, -42 deg hue; lightness [0.82, 0.72, 0.86] light / [0.30, 0.38, 0.26] dark),
/// 16s continuous diagonal 4-stop linear gradient + 3 orbiting radial glows.
struct AnimatedAlbumGradientCanvas: View {
    let primaryColor: UIColor
    let secondaryColor: UIColor
    let isDark: Bool

    private var harmonized: (Color, Color, Color) {
        var h1: CGFloat = 0, s1: CGFloat = 0, l1: CGFloat = 0
        var h2: CGFloat = 0, s2: CGFloat = 0, l2: CGFloat = 0
        primaryColor.toHSL(&h1, &s1, &l1)
        secondaryColor.toHSL(&h2, &s2, &l2)

        let lights: [CGFloat] = isDark ? [0.30, 0.38, 0.26] : [0.82, 0.72, 0.86]
        let c1 = UIColor.fromHSL(h: h1, s: max(s1, 0.64), l: lights[0])
        let c2 = UIColor.fromHSL(h: h2 + 28.0 / 360.0, s: max(s2, 0.70), l: lights[1])
        let c3 = UIColor.fromHSL(h: h1 - 42.0 / 360.0, s: max(s1, 0.72), l: lights[2])
        return (Color(c1), Color(c2), Color(c3))
    }

    var body: some View {
        let (c1, c2, c3) = harmonized
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let phase = (timeline.date.timeIntervalSinceReferenceDate / 16.0)
                .truncatingRemainder(dividingBy: 1.0) * 2.0 * Double.pi
            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let dx = CGFloat(cos(phase)) * w * 0.28
                let dy = CGFloat(sin(phase)) * h * 0.22

                let linear = Gradient(colors: [c1, c2, c3, c1])
                ctx.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(
                        linear,
                        startPoint: CGPoint(x: w * 0.2 + dx, y: h * 0.1 + dy),
                        endPoint: CGPoint(x: w * 0.8 - dx, y: h * 0.9 - dy)
                    )
                )

                let radius = max(w, h) * 0.78
                let centers: [(CGPoint, Color)] = [
                    (CGPoint(x: w * (0.25 + 0.22 * CGFloat(cos(phase))), y: h * (0.28 + 0.18 * CGFloat(sin(phase)))), c2),
                    (CGPoint(x: w * (0.76 + 0.20 * CGFloat(cos(phase + 2.1))), y: h * (0.36 + 0.22 * CGFloat(sin(phase + 2.1)))), c3),
                    (CGPoint(x: w * (0.50 + 0.24 * CGFloat(cos(phase + 4.2))), y: h * (0.76 + 0.18 * CGFloat(sin(phase + 4.2)))), c1)
                ]
                for (center, col) in centers {
                    let radial = Gradient(colors: [col.opacity(0.58), col.opacity(0.0)])
                    ctx.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(radial, center: center, startRadius: 0, endRadius: radius)
                    )
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct AnimatedGradientPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let p = playback.currentPalette
        let fgPrimary: Color = theme.isDark ? .white : Color.black.opacity(0.88)
        let fgSecondary: Color = theme.isDark ? .white.opacity(0.75) : Color.black.opacity(0.58)
        let accentColor: Color = theme.isDark ? .white : theme.accent

        ZStack {
            AnimatedAlbumGradientCanvas(
                primaryColor: p.backgroundColor,
                secondaryColor: p.actionBarColor,
                isDark: theme.isDark
            )

            if prefs.isSnowfall && theme.isDark {
                SnowfallOverlayView()
            }

            VStack(spacing: 12) {
                Spacer(minLength: 10)

                AlbumCoverDisplayView(
                    song: song,
                    forcedStyle: nil,
                    supportsInlineLyrics: true,
                    lyricsActiveColor: fgPrimary,
                    lyricsInactiveColor: fgSecondary.opacity(0.6),
                    onOpenFullLyrics: actions.onOpenLyrics
                )
                .frame(maxHeight: UIScreen.main.bounds.height * 0.48)

                PlayerProgressBarView(
                    activeColor: accentColor,
                    inactiveColor: fgSecondary.opacity(0.28),
                    textColor: fgSecondary
                )

                VStack(spacing: 3) {
                    Text(song.title)
                        .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                        .foregroundColor(fgPrimary)
                        .lineLimit(1)
                        .onTapGesture { actions.onGoToAlbum(song) }
                    Text(song.artistName)
                        .font(CustomFontManager.shared.font(size: 15))
                        .foregroundColor(fgSecondary)
                        .lineLimit(1)
                        .onTapGesture { actions.onGoToArtist(song) }
                    if prefs.isExtraSongInfo && !song.extraInfoText.isEmpty {
                        Text(song.extraInfoText)
                            .font(CustomFontManager.shared.font(size: 11))
                            .foregroundColor(fgSecondary.opacity(0.85))
                    }
                }
                .padding(.horizontal, 24)

                StandardTransportRow(
                    fgPrimary: fgPrimary,
                    fgSecondary: fgSecondary,
                    fabBg: accentColor,
                    fabFg: theme.isDark ? .black : theme.onAccent
                )

                if prefs.isVolumeControlsVisible {
                    PlayerVolumeBarView(tintColor: fgPrimary)
                }

                Spacer(minLength: 4)

                PlayerToolbarRow(
                    song: song,
                    iconColor: fgPrimary,
                    activeColor: accentColor,
                    showDownArrow: false,
                    actions: actions
                )
            }
            .padding(.bottom, 8)
        }
    }
}

// MARK: - 2. YouTube Music Style (`id=20`, Fork Signature Theme)
/// Exact port of `YouTubeMusicPlayerFragment`:
/// Solid darkened album background (`blendARGB(bg, BLACK, 0.28)`), top toolbar with down arrow & overflow,
/// 43% height 16pt rounded cover, left-aligned title/artist, slider w/ underneath timestamps,
/// 72pt white FAB w/ black icon, bottom 2-column uppercase `QUEUE | LYRICS` bar.
struct YouTubeMusicPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager

    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let p = playback.currentPalette
        let bgUI = UIColor.blend(p.backgroundColor, with: .black, ratio: 0.28)
        let fgPrimary = Color(p.primaryTextColor.adjustedForContrast(against: bgUI, minContrast: 4.5))
        let fgSecondary = fgPrimary.opacity(0.72)

        ZStack {
            Color(bgUI).ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Toolbar (56pt: down arrow left, overflow right -> PlayerMenuSheet)
                HStack {
                    Button(action: actions.onCollapse) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(fgPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button(action: actions.onOpenMenu) {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .font(.system(size: 19))
                            .foregroundColor(fgPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .frame(height: 54)

                // 43% height forced Normal 16pt card cover
                AlbumCoverDisplayView(
                    song: song,
                    forcedStyle: .normal,
                    supportsInlineLyrics: false,
                    lyricsActiveColor: fgPrimary,
                    lyricsInactiveColor: fgSecondary,
                    onOpenFullLyrics: actions.onOpenLyrics
                )
                .frame(maxHeight: UIScreen.main.bounds.height * 0.43)
                .padding(.vertical, 8)

                // Left-aligned Title & Artist (24pt H margin)
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(CustomFontManager.shared.font(size: 21, weight: .bold))
                        .foregroundColor(fgPrimary)
                        .lineLimit(1)
                        .onTapGesture { actions.onGoToAlbum(song) }
                    Text(song.artistName)
                        .font(CustomFontManager.shared.font(size: 15))
                        .foregroundColor(fgSecondary)
                        .lineLimit(1)
                        .onTapGesture { actions.onGoToArtist(song) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 12)

                // Full-width slider with timestamps underneath
                PlayerProgressBarView(
                    activeColor: fgPrimary,
                    inactiveColor: fgPrimary.opacity(0.28),
                    textColor: fgSecondary,
                    timestampsUnderneath: true
                )

                // 5-button spread row: Shuffle, Prev, 72pt WHITE FAB, Next, Repeat
                HStack {
                    Button { playback.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 20))
                            .foregroundColor(playback.shuffleMode == .on ? fgPrimary : fgPrimary.opacity(0.4))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button { playback.playPreviousTrack() } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 28))
                            .foregroundColor(fgPrimary)
                            .frame(width: 56, height: 56)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    MetroPlayFAB(
                        isPlaying: playback.isPlaying,
                        isCircular: true,
                        backgroundColor: .white,
                        foregroundColor: .black,
                        size: 72,
                        iconSize: 28
                    ) {
                        playback.togglePlayPause()
                    }
                    Spacer()
                    Button { playback.playNextTrack() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 28))
                            .foregroundColor(fgPrimary)
                            .frame(width: 56, height: 56)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button { playback.cycleRepeatMode() } label: {
                        Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 20))
                            .foregroundColor(playback.repeatMode == .none ? fgPrimary.opacity(0.4) : fgPrimary)
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

                if prefs.isVolumeControlsVisible {
                    PlayerVolumeBarView(tintColor: fgPrimary)
                }

                Spacer()

                // Bottom 2-column uppercase TextButton bar: QUEUE | LYRICS (48pt)
                HStack(spacing: 0) {
                    Button(action: actions.onOpenQueue) {
                        Text(l10n.string("up_next", fallback: "QUEUE").uppercased())
                            .font(CustomFontManager.shared.font(size: 13, weight: .bold))
                            .foregroundColor(fgPrimary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)

                    Button(action: actions.onOpenLyrics) {
                        Text(l10n.string("lyrics").uppercased())
                            .font(CustomFontManager.shared.font(size: 13, weight: .bold))
                            .foregroundColor(fgPrimary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                .frame(height: 48)
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - 3. Spotify Style (`id=21`, Fork Signature Theme)
/// Exact port of `SpotifyPlayerFragment`:
/// 3-stop vertical gradient (35% -> 68% -> 92% black), forced 1:1 16pt cover,
/// dedicated 2-line synced white lyricsPreview bar between art & controls,
/// left title/artist + right favorite heart, 68pt white FAB, bottom left lyrics & right queue icons.
struct SpotifyPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var prefs: PreferencesStore

    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let bg = playback.currentPalette.backgroundColor
        let stop1 = Color(UIColor.blend(bg, with: .black, ratio: 0.35))
        let stop2 = Color(UIColor.blend(bg, with: .black, ratio: 0.68))
        let stop3 = Color(UIColor.blend(bg, with: .black, ratio: 0.92))

        ZStack {
            LinearGradient(colors: [stop1, stop2, stop3], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Toolbar
                HStack {
                    Button(action: actions.onCollapse) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(song.albumName)
                        .font(CustomFontManager.shared.font(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                    Button(action: actions.onOpenMenu) {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .font(.system(size: 19))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .frame(height: 50)

                // 1:1 Album Art
                AlbumCoverDisplayView(
                    song: song,
                    forcedStyle: .normal,
                    supportsInlineLyrics: false,
                    lyricsActiveColor: .white,
                    lyricsInactiveColor: .white.opacity(0.6),
                    onOpenFullLyrics: actions.onOpenLyrics
                )
                .padding(.horizontal, 4)
                .padding(.vertical, 6)

                // Dedicated 2-line synced `lyricsPreview` bar
                if prefs.showLyrics, let synced = playback.currentLyrics.synchronized,
                   let line = synced.activeLine(at: playback.currentTimeMs, lookaheadMs: 400), !line.isEmpty {
                    Text(line)
                        .font(CustomFontManager.shared.font(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: actions.onOpenLyrics)
                }

                Spacer(minLength: 6)

                // Left-aligned Title/Artist + Right-aligned Favorite Heart
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .onTapGesture { actions.onGoToAlbum(song) }
                        Text(song.artistName)
                            .font(CustomFontManager.shared.font(size: 15))
                            .foregroundColor(.white.opacity(0.68))
                            .lineLimit(1)
                            .onTapGesture { actions.onGoToArtist(song) }
                    }
                    Spacer()
                    Button { library.toggleFavorite(song) } label: {
                        let fav = library.isFavorite(song)
                        Image(systemName: fav ? "heart.fill" : "heart")
                            .font(.system(size: 24))
                            .foregroundColor(fav ? Color(hex: 0x1DB954) : .white.opacity(0.85))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 8)

                // Slider with timestamps underneath
                PlayerProgressBarView(
                    activeColor: .white,
                    inactiveColor: .white.opacity(0.28),
                    textColor: .white.opacity(0.68),
                    timestampsUnderneath: true
                )

                // 5-button spread row with 68pt white FAB
                HStack {
                    Button { playback.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 19))
                            .foregroundColor(playback.shuffleMode == .on ? Color(hex: 0x1DB954) : .white.opacity(0.55))
                            .frame(width: 46, height: 46)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button { playback.playPreviousTrack() } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white)
                            .frame(width: 52, height: 52)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    MetroPlayFAB(
                        isPlaying: playback.isPlaying,
                        isCircular: true,
                        backgroundColor: .white,
                        foregroundColor: .black,
                        size: 68,
                        iconSize: 26
                    ) {
                        playback.togglePlayPause()
                    }
                    Spacer()
                    Button { playback.playNextTrack() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white)
                            .frame(width: 52, height: 52)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button { playback.cycleRepeatMode() } label: {
                        Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 19))
                            .foregroundColor(playback.repeatMode == .none ? .white.opacity(0.55) : Color(hex: 0x1DB954))
                            .frame(width: 46, height: 46)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                if prefs.isVolumeControlsVisible {
                    PlayerVolumeBarView(tintColor: .white)
                }

                // Bottom left Lyrics & right Queue icons
                HStack {
                    Button(action: actions.onOpenLyrics) {
                        Image(systemName: "text.quote")
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    AirPlayRoutePickerBridge(tintColor: .white)
                        .frame(width: 32, height: 32)
                    Spacer()
                    Button(action: actions.onOpenQueue) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
    }
}

/// Shared 5-button transport row used by multiple Metro themes.
struct StandardTransportRow: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore

    let fgPrimary: Color
    let fgSecondary: Color
    let fabBg: Color
    let fabFg: Color
    var fabSize: CGFloat = 60
    var useOutlinedPlay: Bool = false

    var body: some View {
        HStack {
            Button { playback.cycleRepeatMode() } label: {
                Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.system(size: 19))
                    .foregroundColor(playback.repeatMode == .none ? fgSecondary.opacity(0.6) : fabBg)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)

            Spacer()

            Button { playback.playPreviousTrack() } label: {
                Image(systemName: useOutlinedPlay ? "backward.end" : "backward.end.fill")
                    .font(.system(size: 26))
                    .foregroundColor(fgPrimary)
                    .frame(width: 50, height: 50)
            }
            .buttonStyle(.plain)

            Spacer()

            if useOutlinedPlay {
                Button { playback.togglePlayPause() } label: {
                    Image(systemName: playback.isPlaying ? "pause.circle" : "play.circle")
                        .font(.system(size: 56, weight: .thin))
                        .foregroundColor(fgPrimary)
                }
                .buttonStyle(.plain)
            } else {
                MetroPlayFAB(
                    isPlaying: playback.isPlaying,
                    isCircular: prefs.isCirclePlayButton,
                    backgroundColor: fabBg,
                    foregroundColor: fabFg,
                    size: fabSize,
                    iconSize: 24
                ) {
                    playback.togglePlayPause()
                }
            }

            Spacer()

            Button { playback.playNextTrack() } label: {
                Image(systemName: useOutlinedPlay ? "forward.end" : "forward.end.fill")
                    .font(.system(size: 26))
                    .foregroundColor(fgPrimary)
                    .frame(width: 50, height: 50)
            }
            .buttonStyle(.plain)

            Spacer()

            Button { playback.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 19))
                    .foregroundColor(playback.shuffleMode == .on ? fabBg : fgSecondary.opacity(0.6))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }
}
