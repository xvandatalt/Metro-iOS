import SwiftUI
import UIKit

// MARK: - Normal, Material, Plain, Simple, MD3

struct NormalMaterialPlainSimplePlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore

    let screen: NowPlayingScreen
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    private var adaptiveBg: Color? {
        guard prefs.isAdaptiveColorApp && screen.supportsAdaptiveAppColor else { return nil }
        return Color(playback.currentPalette.backgroundColor)
    }

    var body: some View {
        let useAdaptive = (adaptiveBg != nil)
        let fg1: Color = useAdaptive ? Color(playback.currentPalette.primaryTextColor) : theme.textPrimary
        let fg2: Color = useAdaptive ? Color(playback.currentPalette.secondaryTextColor) : theme.textSecondary
        let accent: Color = useAdaptive ? Color(playback.currentPalette.primaryTextColor) : theme.accent

        ZStack {
            if let topColor = adaptiveBg {
                LinearGradient(colors: [topColor, theme.surface], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            } else {
                theme.surface.ignoresSafeArea()
            }

            if screen == .normal && prefs.isSnowfall && theme.isDark {
                SnowfallOverlayView()
            }

            VStack(spacing: 12) {
                if screen == .plain {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: 22, weight: .bold))
                            .foregroundColor(fg1)
                            .lineLimit(1)
                        Text(song.artistName)
                            .font(CustomFontManager.shared.font(size: 15))
                            .foregroundColor(fg2)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                } else {
                    Spacer(minLength: 10)
                }

                AlbumCoverDisplayView(
                    song: song,
                    forcedStyle: nil,
                    supportsInlineLyrics: true,
                    lyricsActiveColor: fg1,
                    lyricsInactiveColor: fg2.opacity(0.6),
                    onOpenFullLyrics: actions.onOpenLyrics
                )
                .frame(maxHeight: UIScreen.main.bounds.height * (screen == .md3 ? 0.45 : 0.48))

                if screen == .simple {
                    // Minimalist no-seekbar display
                    Text("\(TimeFormatter.formatMs(playback.currentTimeMs)) / \(TimeFormatter.formatMs(playback.durationMs))")
                        .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                        .foregroundColor(fg2)
                        .padding(.vertical, 6)
                } else {
                    PlayerProgressBarView(
                        activeColor: accent,
                        inactiveColor: accent.opacity(0.24),
                        textColor: fg2
                    )
                }

                if screen != .plain {
                    VStack(spacing: 3) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: screen == .md3 ? 23 : 20, weight: .bold))
                            .foregroundColor(fg1)
                            .lineLimit(1)
                            .onTapGesture { actions.onGoToAlbum(song) }
                        Text(song.artistName)
                            .font(CustomFontManager.shared.font(size: 15))
                            .foregroundColor(fg2)
                            .lineLimit(1)
                            .onTapGesture { actions.onGoToArtist(song) }
                        if prefs.isExtraSongInfo && !song.extraInfoText.isEmpty {
                            Text(song.extraInfoText)
                                .font(CustomFontManager.shared.font(size: 11))
                                .foregroundColor(fg2.opacity(0.8))
                        }
                    }
                    .padding(.horizontal, 24)
                }

                if screen == .md3 {
                    // Material You expressive morphing play button: 40pt squircle <-> circle
                    HStack {
                        Button { playback.cycleRepeatMode() } label: {
                            Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 20))
                                .foregroundColor(playback.repeatMode == .none ? fg2 : theme.accent)
                        }
                        Spacer()
                        Button { playback.playPreviousTrack() } label: {
                            Image(systemName: "backward.end")
                                .font(.system(size: 26))
                                .foregroundColor(fg1)
                        }
                        Spacer()
                        Button { playback.togglePlayPause() } label: {
                            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(theme.onAccent)
                                .frame(width: 72, height: 72)
                                .background(theme.accent)
                                .clipShape(RoundedRectangle(cornerRadius: playback.isPlaying ? 22 : 36, style: .continuous))
                                .animation(.spring(response: 0.35, dampingFraction: 0.72), value: playback.isPlaying)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button { playback.playNextTrack() } label: {
                            Image(systemName: "forward.end")
                                .font(.system(size: 26))
                                .foregroundColor(fg1)
                        }
                        Spacer()
                        Button { playback.toggleShuffle() } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 20))
                                .foregroundColor(playback.shuffleMode == .on ? theme.accent : fg2)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
                } else {
                    StandardTransportRow(
                        fgPrimary: fg1,
                        fgSecondary: fg2,
                        fabBg: accent,
                        fabFg: useAdaptive ? Color(playback.currentPalette.backgroundColor) : theme.onAccent,
                        useOutlinedPlay: screen == .material
                    )
                }

                if prefs.isVolumeControlsVisible {
                    PlayerVolumeBarView(tintColor: fg1)
                }

                Spacer(minLength: 4)

                PlayerToolbarRow(
                    song: song,
                    iconColor: fg1,
                    activeColor: accent,
                    showDownArrow: screen != .normal,
                    actions: actions
                )
            }
            .padding(.bottom, 8)
        }
    }
}

// MARK: - Flat (`id=1`): Left-aligned 52pt square Play, NO Prev/Next (swipe only), pill chips

struct FlatPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 8)
            AlbumCoverDisplayView(
                song: song,
                forcedStyle: .flat,
                supportsInlineLyrics: true,
                lyricsActiveColor: theme.textPrimary,
                lyricsInactiveColor: theme.textSecondary,
                onOpenFullLyrics: actions.onOpenLyrics
            )
            .frame(maxHeight: UIScreen.main.bounds.height * 0.48)

            PlayerProgressBarView(activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24), textColor: theme.textSecondary)

            VStack(alignment: .leading, spacing: 6) {
                Text(song.title.uppercased())
                    .font(CustomFontManager.shared.font(size: 15, weight: .bold))
                    .foregroundColor(theme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(theme.accent)
                    .lineLimit(1)
                Text(song.artistName.uppercased())
                    .font(CustomFontManager.shared.font(size: 12, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(theme.elevatedAccentSurface)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)

            // Left 52x52 square Play/Pause; Right Repeat & Shuffle (NO Prev/Next — swipe art)
            HStack {
                Button { playback.togglePlayPause() } label: {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22))
                        .foregroundColor(theme.onAccent)
                        .frame(width: 52, height: 52)
                        .background(theme.accent)
                }
                .buttonStyle(.plain)
                Spacer()
                Button { playback.cycleRepeatMode() } label: {
                    Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.system(size: 20))
                        .foregroundColor(playback.repeatMode == .none ? theme.textSecondary : theme.accent)
                        .frame(width: 44, height: 44)
                }
                Button { playback.toggleShuffle() } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 20))
                        .foregroundColor(playback.shuffleMode == .on ? theme.accent : theme.textSecondary)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 16)

            if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: theme.textPrimary) }
            Spacer()
            PlayerToolbarRow(song: song, iconColor: theme.textPrimary, activeColor: theme.accent, actions: actions)
        }
        .background(theme.surface.ignoresSafeArea())
    }
}

// MARK: - Blur (`id=4`) & BlurCard (`id=9`)

struct BlurPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    let song: Song
    let isCardVariant: Bool
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        ZStack {
            SongArtworkView(song: song, cornerRadius: 0, size: CGSize(width: 420, height: 420))
                .blur(radius: max(4, CGFloat(prefs.blurAmount) * 1.4))
                .scaleEffect(1.15)
                .ignoresSafeArea()

            LinearGradient(
                colors: [.black.opacity(0.38), .black.opacity(0.55), .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 12) {
                if isCardVariant {
                    VStack(spacing: 3) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(song.artistName)
                            .font(CustomFontManager.shared.font(size: 14))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                    .padding(.top, 14)
                    .padding(.horizontal, 20)

                    ZStack(alignment: .bottom) {
                        AlbumCoverDisplayView(
                            song: song,
                            forcedStyle: .card,
                            supportsInlineLyrics: false,
                            lyricsActiveColor: .white,
                            lyricsInactiveColor: .white.opacity(0.6),
                            onOpenFullLyrics: actions.onOpenLyrics
                        )
                        VStack(spacing: 10) {
                            PlayerProgressBarView(activeColor: .white, inactiveColor: .white.opacity(0.3), textColor: .white.opacity(0.85), timestampsUnderneath: true)
                            StandardTransportRow(fgPrimary: .white, fgSecondary: .white.opacity(0.7), fabBg: .white, fabFg: .black)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 18)
                    }
                } else {
                    Spacer(minLength: 10)
                    AlbumCoverDisplayView(
                        song: song,
                        forcedStyle: nil,
                        supportsInlineLyrics: true,
                        lyricsActiveColor: .white,
                        lyricsInactiveColor: .white.opacity(0.6),
                        onOpenFullLyrics: actions.onOpenLyrics
                    )
                    .frame(maxHeight: UIScreen.main.bounds.height * 0.46)

                    PlayerProgressBarView(activeColor: .white, inactiveColor: .white.opacity(0.28), textColor: .white.opacity(0.8))

                    VStack(spacing: 3) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text("\(song.artistName) • \(song.albumName)")
                            .font(CustomFontManager.shared.font(size: 14))
                            .foregroundColor(.white.opacity(0.78))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 24)

                    StandardTransportRow(fgPrimary: .white, fgSecondary: .white.opacity(0.7), fabBg: .white, fabFg: .black)
                }

                if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: .white) }
                Spacer(minLength: 4)
                PlayerToolbarRow(song: song, iconColor: .white, activeColor: .white, actions: actions)
            }
            .padding(.bottom, 8)
        }
    }
}

// MARK: - Color (`id=5`)

struct ColorPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let p = playback.currentPalette
        let bg = Color(p.backgroundColor)
        let fg1 = Color(p.primaryTextColor)
        let fg2 = Color(p.secondaryTextColor)

        ZStack {
            bg.ignoresSafeArea().animation(.easeInOut(duration: 0.35), value: song.id)
            VStack(spacing: 12) {
                Spacer(minLength: 10)
                AlbumCoverDisplayView(
                    song: song,
                    forcedStyle: nil,
                    supportsInlineLyrics: true,
                    lyricsActiveColor: fg1,
                    lyricsInactiveColor: fg2.opacity(0.6),
                    onOpenFullLyrics: actions.onOpenLyrics
                )
                .frame(maxHeight: UIScreen.main.bounds.height * 0.48)

                PlayerProgressBarView(activeColor: fg1, inactiveColor: fg2.opacity(0.3), textColor: fg2)

                VStack(spacing: 3) {
                    Text(song.title)
                        .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                        .foregroundColor(fg1)
                        .lineLimit(1)
                    Text(song.artistName)
                        .font(CustomFontManager.shared.font(size: 15))
                        .foregroundColor(fg2)
                        .lineLimit(1)
                }
                .padding(.horizontal, 24)

                StandardTransportRow(fgPrimary: fg1, fgSecondary: fg2, fabBg: fg1, fabFg: bg)
                if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: fg1) }
                Spacer(minLength: 4)
                PlayerToolbarRow(song: song, iconColor: fg2, activeColor: fg1, actions: actions)
            }
            .padding(.bottom, 8)
        }
    }
}

// MARK: - Full (`id=2`), Card (`id=6`), Fit (`id=12`), Adaptive (`id=10`)

struct FullCardFitAdaptivePlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var prefs: PreferencesStore
    let screen: NowPlayingScreen
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let p = playback.currentPalette
        switch screen {
        case .full:
            ZStack {
                AlbumCoverDisplayView(song: song, forcedStyle: .full, supportsInlineLyrics: false, lyricsActiveColor: .white, lyricsInactiveColor: .white.opacity(0.6), onOpenFullLyrics: actions.onOpenLyrics)
                    .ignoresSafeArea()
                LinearGradient(colors: [.black.opacity(0.5), .clear, .black.opacity(0.88)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Button(action: actions.onCollapse) {
                            Image(systemName: "chevron.down").font(.system(size: 20, weight: .semibold)).foregroundColor(.white).frame(width: 44, height: 44)
                        }
                        if let next = playback.nextSong {
                            Text("\(L("up_next")): \(next.title)")
                                .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                        }
                        Spacer()
                        SongArtworkView(song: song, cornerRadius: 18, size: CGSize(width: 80, height: 80))
                            .frame(width: 36, height: 36)
                            .onTapGesture { actions.onGoToArtist(song) }
                    }
                    .padding(.horizontal, 12)
                    Spacer()
                    HStack {
                        Button { library.toggleFavorite(song) } label: {
                            Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart").font(.system(size: 22)).foregroundColor(.white)
                        }
                        VStack(spacing: 3) {
                            Text(song.title).font(CustomFontManager.shared.font(size: 22, weight: .bold)).foregroundColor(.white).lineLimit(1)
                            Text(song.artistName).font(CustomFontManager.shared.font(size: 15)).foregroundColor(.white.opacity(0.8)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        Button(action: actions.onOpenMenu) {
                            Image(systemName: "ellipsis").rotationEffect(.degrees(90)).font(.system(size: 20)).foregroundColor(.white)
                        }
                    }
                    .padding(.horizontal, 20)
                    PlayerProgressBarView(activeColor: Color(p.primaryTextColor), inactiveColor: .white.opacity(0.3), textColor: .white.opacity(0.85))
                    StandardTransportRow(fgPrimary: .white, fgSecondary: .white.opacity(0.75), fabBg: Color(p.backgroundColor), fabFg: Color(p.primaryTextColor), fabSize: 64)
                    if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: .white) }
                }
                .padding(.bottom, 22)
            }
        case .card:
            ZStack {
                AlbumCoverDisplayView(song: song, forcedStyle: .full, supportsInlineLyrics: false, lyricsActiveColor: .white, lyricsInactiveColor: .white.opacity(0.6), onOpenFullLyrics: actions.onOpenLyrics)
                    .ignoresSafeArea()
                VStack {
                    PlayerToolbarRow(song: song, iconColor: .white, activeColor: .white, actions: actions)
                        .background(LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))
                    Spacer()
                    VStack(spacing: 10) {
                        PlayerProgressBarView(activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24), textColor: theme.textSecondary)
                        StandardTransportRow(fgPrimary: theme.textPrimary, fgSecondary: theme.textSecondary, fabBg: theme.accent, fabFg: theme.onAccent)
                        if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: theme.textPrimary) }
                        HStack(spacing: 10) {
                            Image(systemName: "music.note").foregroundColor(theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title).font(CustomFontManager.shared.font(size: 15, weight: .bold)).foregroundColor(theme.textPrimary).lineLimit(1)
                                Text(song.artistName).font(CustomFontManager.shared.font(size: 12)).foregroundColor(theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }
                    .padding(.top, 12)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 4)
                    .padding(10)
                }
            }
        case .fit:
            VStack(spacing: 10) {
                AlbumCoverDisplayView(song: song, forcedStyle: .full, supportsInlineLyrics: false, lyricsActiveColor: .white, lyricsInactiveColor: .white.opacity(0.7), onOpenFullLyrics: actions.onOpenLyrics)
                    .frame(maxHeight: .infinity)
                    .clipped()
                PlayerProgressBarView(activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24), textColor: theme.textSecondary)
                VStack(spacing: 2) {
                    Text(song.title).font(CustomFontManager.shared.font(size: 19, weight: .bold)).foregroundColor(theme.textPrimary).lineLimit(1)
                    Text(song.artistName).font(CustomFontManager.shared.font(size: 14)).foregroundColor(theme.textSecondary).lineLimit(1)
                }
                .padding(.horizontal, 20)
                StandardTransportRow(fgPrimary: theme.textPrimary, fgSecondary: theme.textSecondary, fabBg: theme.accent, fabFg: theme.onAccent)
                PlayerToolbarRow(song: song, iconColor: theme.textPrimary, activeColor: theme.accent, actions: actions)
            }
            .background(theme.surface.ignoresSafeArea())
        default: // .adaptive
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button(action: actions.onCollapse) {
                        Image(systemName: "chevron.down").font(.system(size: 19, weight: .semibold)).foregroundColor(theme.textPrimary).frame(width: 44, height: 44)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(song.title).font(CustomFontManager.shared.font(size: 16, weight: .bold)).foregroundColor(theme.textPrimary).lineLimit(1)
                        Text(song.artistName).font(CustomFontManager.shared.font(size: 12)).foregroundColor(theme.textSecondary).lineLimit(1)
                    }
                    Spacer()
                    Button(action: actions.onOpenMenu) {
                        Image(systemName: "ellipsis").rotationEffect(.degrees(90)).foregroundColor(theme.textPrimary).frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, 8)

                AlbumCoverDisplayView(song: song, forcedStyle: .fullCard, supportsInlineLyrics: false, lyricsActiveColor: .white, lyricsInactiveColor: .white.opacity(0.6), onOpenFullLyrics: actions.onOpenLyrics)
                    .frame(maxHeight: .infinity)

                PlayerProgressBarView(activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24), textColor: theme.textSecondary)
                StandardTransportRow(fgPrimary: theme.textPrimary, fgSecondary: theme.textSecondary, fabBg: theme.accent, fabFg: theme.onAccent)
                if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: theme.textPrimary) }
                PlayerToolbarRow(song: song, iconColor: theme.textPrimary, activeColor: theme.accent, showDownArrow: false, actions: actions)
            }
            .background(theme.surface.ignoresSafeArea())
        }
    }
}

// MARK: - Tiny (`id=7`): Full-screen vertical progress fill + 90-deg rotated text + tap Play/Pause + drag seek

struct TinyPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let p = playback.currentPalette
        let fillCol = Color(p.backgroundColor)
        let textCol = Color(p.primaryTextColor)

        GeometryReader { geo in
            let fillHeight = geo.size.height * CGFloat(playback.progressFraction)
            ZStack(alignment: .bottom) {
                theme.surface.ignoresSafeArea()
                fillCol
                    .frame(height: max(0, fillHeight))
                    .frame(maxWidth: .infinity)
                    .ignoresSafeArea()

                HStack {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: 32, weight: .bold))
                            .foregroundColor(textCol)
                            .lineLimit(1)
                        Text(song.artistName)
                            .font(CustomFontManager.shared.font(size: 18, weight: .medium))
                            .foregroundColor(textCol.opacity(0.8))
                            .lineLimit(1)
                        Text(TimeFormatter.formatMs(playback.currentTimeMs))
                            .font(CustomFontManager.shared.font(size: 28, weight: .bold))
                            .foregroundColor(textCol)
                    }
                    .rotationEffect(.degrees(-90))
                    .frame(width: geo.size.width * 0.65)

                    Spacer()

                    VStack(spacing: 22) {
                        Button { playback.cycleRepeatMode() } label: {
                            Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 22))
                                .foregroundColor(playback.repeatMode == .none ? textCol.opacity(0.45) : textCol)
                        }
                        Button { playback.toggleShuffle() } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 22))
                                .foregroundColor(playback.shuffleMode == .on ? textCol : textCol.opacity(0.45))
                        }
                    }
                    .padding(.trailing, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                PlayerToolbarRow(song: song, iconColor: textCol, activeColor: textCol, showLyricsToggle: false, actions: actions)
                    .padding(.bottom, 8)
            }
            .contentShape(Rectangle())
            .onTapGesture { playback.togglePlayPause() }
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { val in
                        if abs(val.translation.height) > abs(val.translation.width) {
                            let ratio = 1.0 - max(0, min(1, val.location.y / max(1, geo.size.height)))
                            playback.seek(toMs: Int64(Double(playback.durationMs) * ratio))
                        }
                    }
                    .onEnded { val in
                        if abs(val.translation.width) > 50 {
                            if val.translation.width < 0 { playback.playNextTrack() } else { playback.playPreviousTrack() }
                        }
                    }
            )
        }
    }
}

// MARK: - Circle (`id=15`): Rotating 280pt turntable disc (10s/rev) + centered FAB + Prev/Next only

struct CirclePlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        VStack(spacing: 16) {
            PlayerToolbarRow(song: song, iconColor: theme.textPrimary, activeColor: theme.accent, showLyricsToggle: false, actions: actions)

            Spacer()

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !playback.isPlaying)) { timeline in
                let angle = playback.isPlaying
                    ? (timeline.date.timeIntervalSinceReferenceDate / 10.0).truncatingRemainder(dividingBy: 1.0) * 360.0
                    : 0.0
                ZStack {
                    Circle()
                        .stroke(theme.accent.opacity(0.24), lineWidth: 5)
                        .frame(width: 288, height: 288)
                    Circle()
                        .trim(from: 0, to: CGFloat(playback.progressFraction))
                        .stroke(theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 288, height: 288)

                    SongArtworkView(song: song, cornerRadius: 132, size: CGSize(width: 560, height: 560))
                        .frame(width: 264, height: 264)
                        .rotationEffect(.degrees(angle))

                    Color.black.opacity(0.28)
                        .frame(width: 264, height: 264)
                        .clipShape(Circle())

                    HStack(spacing: 28) {
                        Button { playback.playPreviousTrack() } label: {
                            Image(systemName: "backward.end.fill").font(.system(size: 26)).foregroundColor(.white)
                        }
                        MetroPlayFAB(isPlaying: playback.isPlaying, isCircular: true, backgroundColor: theme.accent, foregroundColor: theme.onAccent, size: 64) {
                            playback.togglePlayPause()
                        }
                        Button { playback.playNextTrack() } label: {
                            Image(systemName: "forward.end.fill").font(.system(size: 26)).foregroundColor(.white)
                        }
                    }
                }
            }

            VStack(spacing: 4) {
                Text(song.title).font(CustomFontManager.shared.font(size: 20, weight: .bold)).foregroundColor(theme.textPrimary).lineLimit(1)
                Text(song.artistName).font(CustomFontManager.shared.font(size: 15)).foregroundColor(theme.textSecondary).lineLimit(1)
            }
            .padding(.horizontal, 24)

            PlayerProgressBarView(activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24), textColor: theme.textSecondary)
            if prefs.isVolumeControlsVisible { PlayerVolumeBarView(tintColor: theme.textPrimary) }

            Spacer()
        }
        .background(theme.surface.ignoresSafeArea())
    }
}

// MARK: - Peek (`id=14`): Compact half-height sheet player (72x72 thumbnail)

struct PeekPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        VStack(spacing: 0) {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: actions.onCollapse)

            VStack(spacing: 14) {
                PlayerToolbarRow(song: song, iconColor: theme.textPrimary, activeColor: theme.accent, showLyricsToggle: false, actions: actions)

                HStack(spacing: 14) {
                    SongArtworkView(song: song, cornerRadius: 8, size: CGSize(width: 180, height: 180))
                        .frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(song.title).font(CustomFontManager.shared.font(size: 18, weight: .bold)).foregroundColor(theme.textPrimary).lineLimit(1)
                        Text(song.artistName).font(CustomFontManager.shared.font(size: 14)).foregroundColor(theme.textSecondary).lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)

                PlayerProgressBarView(activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24), textColor: theme.textSecondary)

                StandardTransportRow(fgPrimary: theme.textPrimary, fgSecondary: theme.textSecondary, fabBg: theme.accent, fabFg: theme.onAccent, fabSize: 58)
            }
            .padding(.bottom, 20)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

// MARK: - Classic (`id=16`) & Gradient (`id=17`): Built-in Queue Drawer / Peek Bar

struct ClassicGradientPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var library: LibraryStore
    let screen: NowPlayingScreen
    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        let p = playback.currentPalette
        let bg = Color(p.backgroundColor)
        let fg1 = Color(p.primaryTextColor)
        let fg2 = Color(p.secondaryTextColor)

        ZStack {
            bg.ignoresSafeArea()
            VStack(spacing: 0) {
                if screen == .classic {
                    ZStack(alignment: .top) {
                        AlbumCoverDisplayView(song: song, forcedStyle: .full, supportsInlineLyrics: true, lyricsActiveColor: fg1, lyricsInactiveColor: fg2, onOpenFullLyrics: actions.onOpenLyrics)
                            .aspectRatio(1, contentMode: .fit)
                        PlayerToolbarRow(song: song, iconColor: .white, activeColor: .white, actions: actions)
                            .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
                    }
                    PlayerProgressBarView(activeColor: fg1, inactiveColor: fg2.opacity(0.3), textColor: fg2)
                        .padding(.top, 10)
                    StandardTransportRow(fgPrimary: fg1, fgSecondary: fg2, fabBg: fg1, fabFg: bg)
                    Spacer()
                    // Expandable Queue Drawer Preview Card (`TopCornerCardView` 16pt)
                    Button(action: actions.onOpenQueue) {
                        VStack(alignment: .leading, spacing: 4) {
                            Capsule().fill(theme.textSecondary.opacity(0.4)).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.top, 8)
                            Text(song.title).font(CustomFontManager.shared.font(size: 16, weight: .bold)).foregroundColor(theme.textPrimary).lineLimit(1)
                            Text("\(L("up_next")): \(playback.nextSong?.title ?? "-")")
                                .font(CustomFontManager.shared.font(size: 13))
                                .foregroundColor(theme.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    // Gradient (`id=17`)
                    ZStack(alignment: .bottom) {
                        AlbumCoverDisplayView(song: song, forcedStyle: .full, supportsInlineLyrics: false, lyricsActiveColor: .white, lyricsInactiveColor: .white.opacity(0.7), onOpenFullLyrics: actions.onOpenLyrics)
                            .frame(maxHeight: .infinity)
                            .clipped()
                        LinearGradient(colors: [.clear, bg], startPoint: .center, endPoint: .bottom)
                            .frame(height: 160)
                    }
                    HStack {
                        Button { library.toggleFavorite(song) } label: {
                            Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart").font(.system(size: 20)).foregroundColor(fg1)
                        }
                        VStack(spacing: 2) {
                            Text(song.title).font(CustomFontManager.shared.font(size: 20, weight: .bold)).foregroundColor(fg1).lineLimit(1)
                            Text(song.artistName).font(CustomFontManager.shared.font(size: 14)).foregroundColor(fg2).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        Button(action: actions.onOpenMenu) {
                            Image(systemName: "ellipsis").rotationEffect(.degrees(90)).font(.system(size: 20)).foregroundColor(fg1)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)

                    PlayerProgressBarView(activeColor: fg1, inactiveColor: fg2.opacity(0.3), textColor: fg2)
                    HStack(spacing: 36) {
                        Button { playback.playPreviousTrack() } label: { Image(systemName: "backward.end.fill").font(.system(size: 26)).foregroundColor(fg1) }
                        Button { playback.togglePlayPause() } label: {
                            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 36)).foregroundColor(fg1)
                        }
                        Button { playback.playNextTrack() } label: { Image(systemName: "forward.end.fill").font(.system(size: 26)).foregroundColor(fg1) }
                    }
                    .padding(.vertical, 12)

                    // Bottom Queue Peek Bar with Repeat & Shuffle
                    HStack(spacing: 12) {
                        Button(action: actions.onOpenQueue) {
                            HStack(spacing: 8) {
                                Image(systemName: "list.bullet").foregroundColor(fg1)
                                Text(playback.nextSong?.title ?? L("playing_queue"))
                                    .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                                    .foregroundColor(fg1)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button { playback.cycleRepeatMode() } label: {
                            Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                                .foregroundColor(playback.repeatMode == .none ? fg2.opacity(0.6) : fg1)
                        }
                        Button { playback.toggleShuffle() } label: {
                            Image(systemName: "shuffle")
                                .foregroundColor(playback.shuffleMode == .on ? fg1 : fg2.opacity(0.6))
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(Color(p.backgroundColor.darkened(by: 0.25)))
                }
            }
        }
    }
}
