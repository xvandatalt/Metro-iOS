import SwiftUI
import AVKit
import MediaPlayer

struct PlayerActions {
    let onCollapse: () -> Void
    let onOpenQueue: () -> Void
    let onOpenLyrics: () -> Void
    let onOpenMenu: () -> Void
    let onOpenSleepTimer: () -> Void
    let onOpenPlaybackSpeed: () -> Void
    let onOpenBookmarks: () -> Void
    let onOpenDriveMode: () -> Void
    let onOpenEqualizer: () -> Void
    let onGoToAlbum: (Song) -> Void
    let onGoToArtist: (Song) -> Void
    let onAddToPlaylist: (Song) -> Void
    let onShare: (Song) -> Void
    let onShowDetails: (Song) -> Void
    let onTagEditor: (Song) -> Void
    let onDeleteSong: (Song) -> Void
}

/// Renders Album Artwork honoring all 6 `AlbumCoverStyle` variants + optional `REPLACE_COVER` / `OVER_COVER` lyrics + swipe-skip gesture.
struct AlbumCoverDisplayView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore

    let song: Song
    let forcedStyle: AlbumCoverStyle?
    let supportsInlineLyrics: Bool
    let lyricsActiveColor: Color
    let lyricsInactiveColor: Color
    let onOpenFullLyrics: () -> Void

    private var effectiveStyle: AlbumCoverStyle {
        forcedStyle ?? prefs.albumCoverStyle
    }

    private var showReplaceLyrics: Bool {
        supportsInlineLyrics && prefs.showLyrics && prefs.lyricsDisplayType == .replaceCover && playback.currentLyrics.hasSynchronized
    }

    private var showOverLyrics: Bool {
        prefs.showLyrics && prefs.lyricsDisplayType == .overCover && playback.currentLyrics.hasSynchronized
    }

    var body: some View {
        ZStack {
            if showReplaceLyrics, let synced = playback.currentLyrics.synchronized {
                CoverLyricsReplaceView(
                    lyrics: synced,
                    currentTimeMs: playback.currentTimeMs,
                    activeColor: lyricsActiveColor,
                    inactiveColor: lyricsInactiveColor,
                    onSeek: { playback.seek(toMs: $0) },
                    onOpenFull: onOpenFullLyrics
                )
            } else {
                styledArtwork
                    .id(song.id)
                    .scaleEffect(playback.isPlaying ? 1.0 : 0.93)
                    .animation(.spring(response: 0.42, dampingFraction: 0.76), value: playback.isPlaying)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.95)),
                        removal: .opacity.combined(with: .scale(scale: 0.95))
                    ))
                    .animation(.easeInOut(duration: 0.26), value: song.id)
                    .overlay(
                        Group {
                            if showOverLyrics, let synced = playback.currentLyrics.synchronized {
                                CoverLyricsOverlayView(
                                    lyrics: synced,
                                    currentTimeMs: playback.currentTimeMs,
                                    onTap: onOpenFullLyrics
                                )
                            }
                        },
                        alignment: .center
                    )
            }
        }
        .gesture(
            DragGesture(minimumDistance: 28)
                .onEnded { val in
                    if abs(val.translation.width) > abs(val.translation.height) * 1.4 {
                        if val.translation.width < -40 {
                            playback.playNextTrack()
                        } else if val.translation.width > 40 {
                            playback.playPreviousTrack()
                        }
                    }
                }
        )
    }

    @ViewBuilder
    private var styledArtwork: some View {
        switch effectiveStyle {
        case .normal:
            SongArtworkView(song: song, cornerRadius: 16, size: CGSize(width: 680, height: 680))
                .aspectRatio(1, contentMode: .fit)
                .padding(.horizontal, 16)
                .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 6)
        case .flat:
            SongArtworkView(song: song, cornerRadius: 0, size: CGSize(width: 680, height: 680))
                .aspectRatio(1, contentMode: .fit)
                .padding(.horizontal, 16)
        case .circle:
            SongArtworkView(song: song, cornerRadius: 400, size: CGSize(width: 680, height: 680))
                .aspectRatio(1, contentMode: .fit)
                .padding(.horizontal, 20)
                .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 6)
        case .card:
            ZStack(alignment: .bottom) {
                SongArtworkView(song: song, cornerRadius: 24, size: CGSize(width: 680, height: 680))
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .padding(.horizontal, 16)
            .shadow(color: .black.opacity(0.20), radius: 8, x: 0, y: 4)
        case .full:
            SongArtworkView(song: song, cornerRadius: 0, size: CGSize(width: 800, height: 800))
        case .fullCard:
            SongArtworkView(song: song, cornerRadius: 24, size: CGSize(width: 680, height: 680))
                .padding(.horizontal, 16)
                .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 5)
        }
    }
}

/// Shared Seekbar supporting inline timestamps (`Normal`, `MD3`, etc.) or underneath timestamps (`YouTubeMusic`, `Spotify`).
struct PlayerProgressBarView: View {
    @EnvironmentObject var playback: PlaybackController

    let activeColor: Color
    let inactiveColor: Color
    let textColor: Color
    var timestampsUnderneath: Bool = false

    @State private var dragValue: Double = 0
    @State private var isDragging = false

    var body: some View {
        let currentMs = isDragging ? Int64(dragValue) : playback.currentTimeMs
        let maxVal = max(1.0, Double(playback.durationMs))

        if timestampsUnderneath {
            VStack(spacing: 2) {
                MetroSlider(
                    value: Binding(get: { isDragging ? dragValue : Double(playback.currentTimeMs) }, set: { dragValue = $0 }),
                    range: 0...maxVal,
                    activeColor: activeColor,
                    inactiveColor: inactiveColor
                ) { editing in
                    isDragging = editing
                    if !editing { playback.seek(toMs: Int64(dragValue)) }
                }
                HStack {
                    Text(TimeFormatter.formatMs(currentMs))
                        .font(CustomFontManager.shared.font(size: 12))
                        .foregroundColor(textColor)
                    Spacer()
                    Text(TimeFormatter.formatMs(playback.durationMs))
                        .font(CustomFontManager.shared.font(size: 12))
                        .foregroundColor(textColor)
                }
            }
            .padding(.horizontal, 20)
        } else {
            HStack(spacing: 10) {
                Text(TimeFormatter.formatMs(currentMs))
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(textColor)
                    .frame(width: 44, alignment: .leading)
                MetroSlider(
                    value: Binding(get: { isDragging ? dragValue : Double(playback.currentTimeMs) }, set: { dragValue = $0 }),
                    range: 0...maxVal,
                    activeColor: activeColor,
                    inactiveColor: inactiveColor
                ) { editing in
                    isDragging = editing
                    if !editing { playback.seek(toMs: Int64(dragValue)) }
                }
                Text(TimeFormatter.formatMs(playback.durationMs))
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(textColor)
                    .frame(width: 44, alignment: .trailing)
            }
            .padding(.horizontal, 16)
        }
    }
}

/// Inline System Volume Bar + AirPlay output picker (`VolumeFragment` when `toggle_volume == true`).
struct PlayerVolumeBarView: View {
    let tintColor: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 13))
                .foregroundColor(tintColor.opacity(0.75))
            SystemVolumeSliderBridge(tintColor: UIColor(tintColor))
                .frame(height: 28)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 13))
                .foregroundColor(tintColor.opacity(0.75))
            AirPlayRoutePickerBridge(tintColor: UIColor(tintColor))
                .frame(width: 28, height: 28)
        }
        .padding(.horizontal, 24)
    }
}

private struct SystemVolumeSliderBridge: UIViewRepresentable {
    let tintColor: UIColor
    func makeUIView(context: Context) -> MPVolumeView {
        let v = MPVolumeView(frame: .zero)
        v.tintColor = tintColor
        return v
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {
        uiView.tintColor = tintColor
    }
}

struct AirPlayRoutePickerBridge: UIViewRepresentable {
    let tintColor: UIColor
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = tintColor
        picker.activeTintColor = tintColor
        return picker
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tintColor
    }
}

/// Shared Bottom Toolbar (`menu_player.xml` icons: Down, Sleep Timer, Lyrics, Favorite, Queue, Overflow -> PlayerMenuSheet).
struct PlayerToolbarRow: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var prefs: PreferencesStore

    let song: Song
    let iconColor: Color
    let activeColor: Color
    var showDownArrow: Bool = true
    var showLyricsToggle: Bool = true
    var showQueueButton: Bool = true
    let actions: PlayerActions

    var body: some View {
        HStack(spacing: 4) {
            if showDownArrow {
                Button(action: actions.onCollapse) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundColor(iconColor)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button(action: actions.onOpenSleepTimer) {
                Image(systemName: playback.sleepTimerEndDate != nil ? "moon.zzz.fill" : "timer")
                    .font(.system(size: 18))
                    .foregroundColor(playback.sleepTimerEndDate != nil ? activeColor : iconColor)
                    .frame(width: 42, height: 44)
            }
            .buttonStyle(.plain)

            if showLyricsToggle {
                Button {
                    prefs.showLyrics.toggle()
                } label: {
                    Image(systemName: prefs.showLyrics ? "text.quote" : "quote.bubble")
                        .font(.system(size: 18))
                        .foregroundColor(prefs.showLyrics ? activeColor : iconColor)
                        .frame(width: 42, height: 44)
                }
                .buttonStyle(.plain)
            }

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.52)) {
                    library.toggleFavorite(song)
                }
            } label: {
                let fav = library.isFavorite(song)
                Image(systemName: fav ? "heart.fill" : "heart")
                    .font(.system(size: 18))
                    .foregroundColor(fav ? activeColor : iconColor)
                    .scaleEffect(fav ? 1.18 : 1.0)
                    .animation(.spring(response: 0.28, dampingFraction: 0.5), value: fav)
                    .frame(width: 42, height: 44)
            }
            .buttonStyle(MetroPressableStyle(scale: 0.85))

            if showQueueButton {
                Button(action: actions.onOpenQueue) {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 18))
                        .foregroundColor(iconColor)
                        .frame(width: 42, height: 44)
                }
                .buttonStyle(.plain)
            }

            Button(action: actions.onOpenMenu) {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 18))
                    .foregroundColor(iconColor)
                    .frame(width: 42, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .frame(height: 50)
    }
}

/// Optional Snowfall effect matching `SnowfallView` (75 flakes on dark mode).
struct SnowfallOverlayView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                for i in 0..<60 {
                    let seed = Double(i) * 13.37
                    let speed = 18.0 + (seed.truncatingRemainder(dividingBy: 26.0))
                    let xBase = (sin(seed) * 0.5 + 0.5) * size.width
                    let xDrift = sin(t * 0.7 + seed) * 18.0
                    let y = (t * speed + seed * 47.0).truncatingRemainder(dividingBy: max(1, size.height))
                    let r = 1.5 + (seed.truncatingRemainder(dividingBy: 2.5))
                    let rect = CGRect(x: xBase + xDrift, y: y, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.35)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Exact port of fork's full-screen `PlayerMenuDialog` (`menu_player.xml`).
struct PlayerMenuSheet: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let song: Song
    let theme: MetroThemeColors
    let actions: PlayerActions

    var body: some View {
        NavigationView {
            List {
                menuRow(l10n.string("action_sleep_timer"), icon: "timer") { dismissThen(actions.onOpenSleepTimer) }
                menuRow(l10n.string("action_toggle_lyrics", fallback: "Toggle synced lyrics"), icon: "text.quote") {
                    prefs.showLyrics.toggle()
                    presentationMode.wrappedValue.dismiss()
                }
                menuRow(library.isFavorite(song) ? l10n.string("action_remove_from_favorites", fallback: "Remove from favorites") : l10n.string("favorites"), icon: library.isFavorite(song) ? "heart.fill" : "heart") {
                    library.toggleFavorite(song)
                    presentationMode.wrappedValue.dismiss()
                }
                menuRow(l10n.string("playing_queue"), icon: "list.bullet") { dismissThen(actions.onOpenQueue) }
                menuRow(l10n.string("playback_settings", fallback: "Playback speed"), icon: "speedometer") { dismissThen(actions.onOpenPlaybackSpeed) }
                menuRow(l10n.string("drive_mode"), icon: "car.fill") { dismissThen(actions.onOpenDriveMode) }
                menuRow(l10n.string("action_go_to_album"), icon: "square.stack") { dismissThen { actions.onGoToAlbum(song) } }
                menuRow(l10n.string("action_go_to_artist"), icon: "music.mic") { dismissThen { actions.onGoToArtist(song) } }
                menuRow(l10n.string("action_add_to_playlist"), icon: "text.badge.plus") { dismissThen { actions.onAddToPlaylist(song) } }
                menuRow(l10n.string("action_bookmarks", fallback: "Bookmarks"), icon: "bookmark") { dismissThen(actions.onOpenBookmarks) }
                menuRow(l10n.string("action_share"), icon: "square.and.arrow.up") { dismissThen { actions.onShare(song) } }
                menuRow(l10n.string("action_clear_playing_queue"), icon: "trash.slash") {
                    playback.clearQueue()
                    presentationMode.wrappedValue.dismiss()
                }
                menuRow(l10n.string("action_details"), icon: "info.circle") { dismissThen { actions.onShowDetails(song) } }
                menuRow(l10n.string("lyrics"), icon: "doc.plaintext") { dismissThen(actions.onOpenLyrics) }
                menuRow(l10n.string("equalizer"), icon: "slider.vertical.3") { dismissThen(actions.onOpenEqualizer) }
                if song.source == .sandbox {
                    menuRow(l10n.string("action_tag_editor"), icon: "tag") { dismissThen { actions.onTagEditor(song) } }
                    menuRow(l10n.string("action_delete_from_device"), icon: "trash", destructive: true) { dismissThen { actions.onDeleteSong(song) } }
                }
            }
            .listStyle(.plain)
            .navigationTitle(song.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { presentationMode.wrappedValue.dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                }
            }
        }
    }

    private func menuRow(_ title: String, icon: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(destructive ? .red : theme.accent)
                    .frame(width: 28)
                Text(title)
                    .font(CustomFontManager.shared.font(size: 16, weight: .medium))
                    .foregroundColor(destructive ? .red : theme.textPrimary)
                Spacer()
            }
            .padding(.vertical, 6)
        }
        .listRowBackground(theme.surface)
    }

    private func dismissThen(_ block: @escaping () -> Void) {
        presentationMode.wrappedValue.dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { block() }
    }
}

/// Full-Screen Driving Mode (`DriveModeActivity.kt`): blurred artwork backdrop + oversized high-contrast controls.
struct DrivingModeView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var prefs: PreferencesStore
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        if let song = playback.currentSong {
            ZStack {
                SongArtworkView(song: song, cornerRadius: 0, size: CGSize(width: 480, height: 480))
                    .blur(radius: 26)
                    .scaleEffect(1.15)
                    .ignoresSafeArea()
                Color.black.opacity(0.62).ignoresSafeArea()

                VStack(spacing: 24) {
                    HStack {
                        Spacer()
                        Button { presentationMode.wrappedValue.dismiss() } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(.white.opacity(0.85))
                        }
                        .padding(16)
                    }

                    Spacer()

                    VStack(spacing: 8) {
                        Text(song.title)
                            .font(CustomFontManager.shared.font(size: 28, weight: .bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        Text(song.artistName)
                            .font(CustomFontManager.shared.font(size: 19, weight: .medium))
                            .foregroundColor(.white.opacity(0.78))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 24)

                    PlayerProgressBarView(activeColor: .white, inactiveColor: .white.opacity(0.28), textColor: .white.opacity(0.85))
                        .padding(.vertical, 8)

                    HStack(spacing: 34) {
                        Button { playback.playPreviousTrack() } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 40))
                                .foregroundColor(.white)
                        }
                        Button { playback.togglePlayPause() } label: {
                            Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 86))
                                .foregroundColor(.white)
                        }
                        Button { playback.playNextTrack() } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 40))
                                .foregroundColor(.white)
                        }
                    }

                    HStack(spacing: 42) {
                        Button { playback.cycleRepeatMode() } label: {
                            Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 26))
                                .foregroundColor(playback.repeatMode == .none ? .white.opacity(0.45) : .white)
                        }
                        Button { library.toggleFavorite(song) } label: {
                            Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart")
                                .font(.system(size: 28))
                                .foregroundColor(library.isFavorite(song) ? .red : .white.opacity(0.85))
                        }
                        Button { playback.toggleShuffle() } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 26))
                                .foregroundColor(playback.shuffleMode == .on ? .white : .white.opacity(0.45))
                        }
                    }
                    .padding(.top, 12)

                    Spacer()
                }
            }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = prefs.keepScreenOn }
        }
    }
}
