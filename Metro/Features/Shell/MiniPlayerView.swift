import SwiftUI

/// Exact port of Metro Android `MiniPlayerFragment` (`fragment_mini_player.xml`):
/// Height 56pt, 40x40 artwork (6pt radius), single-line "title • artist",
/// circular progress around Play/Pause, optional Prev/Next (`isExtraControls`), horizontal swipe skip.
struct MiniPlayerView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    let theme: MetroThemeColors
    let onExpand: () -> Void

    var body: some View {
        if let song = playback.currentSong {
            HStack(spacing: 12) {
                SongArtworkView(song: song, cornerRadius: 6, size: CGSize(width: 120, height: 120))
                    .frame(width: 40, height: 40)
                    .padding(.leading, 12)
                    .id(song.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: song.id)

                // Single-line "title • artist" with primary & secondary text styling
                HStack(spacing: 4) {
                    Text(song.title)
                        .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)
                    Text("•")
                        .font(CustomFontManager.shared.font(size: 14))
                        .foregroundColor(theme.textSecondary)
                    Text(song.artistName)
                        .font(CustomFontManager.shared.font(size: 14))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    if prefs.isExtraControls || UIDevice.current.userInterfaceIdiom == .pad {
                        Button { playback.playPreviousTrack() } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 16))
                                .foregroundColor(theme.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                    }

                    CircularProgressPlayButton(
                        progress: playback.progressFraction,
                        isPlaying: playback.isPlaying,
                        accentColor: theme.accent,
                        iconColor: theme.textPrimary
                    ) {
                        playback.togglePlayPause()
                    }

                    if prefs.isExtraControls || UIDevice.current.userInterfaceIdiom == .pad {
                        Button { playback.playNextTrack() } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 16))
                                .foregroundColor(theme.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.trailing, 8)
            }
            .frame(height: 56)
            .background(theme.slidingPanelSurface)
            .contentShape(Rectangle())
            .onTapGesture { onExpand() }
            .gesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { value in
                        if abs(value.translation.width) > abs(value.translation.height) * 1.5 {
                            if value.translation.width < -40 {
                                playback.playNextTrack()
                            } else if value.translation.width > 40 {
                                playback.playPreviousTrack()
                            }
                        } else if value.translation.height < -35 {
                            onExpand()
                        } else if value.translation.height > 45 && prefs.isSwipeToDismiss {
                            playback.clearQueue()
                        }
                    }
            )
        }
    }
}
