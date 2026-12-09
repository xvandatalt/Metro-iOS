import SwiftUI

/// Shared Library UI building blocks:
/// - 6 Metro GridStyles (`Grid`, `Card`, `ColoredCard`, `Circular`, `Image`, `GradientImage`)
/// - Standard Song List Row (`item_list.xml`) & Album Track Row (`item_song.xml`)
/// - Song Context Menu (matching `menu_item_song.xml`: Play next, Enqueue, Add to playlist, Go to album/artist, Share, Details, Blacklist, Hide song, Delete)
/// - Multi-Select Contextual Action Bar (CAB)
/// - Shuffle FAB
struct SongRowView: View {
    let song: Song
    let theme: MetroThemeColors
    let isPlaying: Bool
    var isSelected: Bool = false
    var trailingTrackInfo: String? = nil
    let onTap: () -> Void
    var onLongPress: (() -> Void)? = nil
    let menuActions: SongMenuActions

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                SongArtworkView(song: song, cornerRadius: 8, size: CGSize(width: 120, height: 120))
                    .frame(width: 45, height: 45)
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.accent.opacity(0.78))
                        .frame(width: 45, height: 45)
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(theme.onAccent)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if isPlaying {
                        PlayingEqualizerIndicator(isPlaying: true, color: theme.accent)
                    }
                    Text(song.title)
                        .font(CustomFontManager.shared.font(size: 14, weight: isPlaying ? .semibold : .medium))
                        .foregroundColor(isPlaying ? theme.accent : theme.textPrimary)
                        .lineLimit(1)
                }
                Text(song.artistName)
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let info = trailingTrackInfo {
                Text(info)
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(theme.textSecondary)
            }

            if !isSelected {
                Menu {
                    songContextMenuItems(song: song, actions: menuActions)
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(trailingTrackInfo == nil ? 90 : 0))
                        .font(.system(size: 16))
                        .foregroundColor(theme.textSecondary)
                        .frame(width: 40, height: 44)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(isSelected ? theme.activeIndicatorPill : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .onLongPressGesture { onLongPress?() }
    }
}

struct SongMenuActions {
    let onPlayNext: (Song) -> Void
    let onEnqueue: (Song) -> Void
    let onAddToPlaylist: ([Song]) -> Void
    let onGoToAlbum: (Song) -> Void
    let onGoToArtist: (Song) -> Void
    let onShare: (Song) -> Void
    let onShowDetails: (Song) -> Void
    let onTagEditor: (Song) -> Void
    let onBlacklistFolder: (Song) -> Void
    let onHideSong: (Song) -> Void
    let onDeleteSong: (Song) -> Void
}

@ViewBuilder
func songContextMenuItems(song: Song, actions: SongMenuActions) -> some View {
    Button { actions.onPlayNext(song) } label: {
        Label(L("action_play_next"), systemImage: "text.insert")
    }
    Button { actions.onEnqueue(song) } label: {
        Label(L("action_add_to_playing_queue"), systemImage: "text.append")
    }
    Button { actions.onAddToPlaylist([song]) } label: {
        Label(L("action_add_to_playlist"), systemImage: "text.badge.plus")
    }
    Divider()
    Button { actions.onGoToAlbum(song) } label: {
        Label(L("action_go_to_album"), systemImage: "square.stack")
    }
    Button { actions.onGoToArtist(song) } label: {
        Label(L("action_go_to_artist"), systemImage: "music.mic")
    }
    Divider()
    Button { actions.onShare(song) } label: {
        Label(L("action_share"), systemImage: "square.and.arrow.up")
    }
    Button { actions.onShowDetails(song) } label: {
        Label(L("action_details"), systemImage: "info.circle")
    }
    if song.source == .sandbox {
        Button { actions.onTagEditor(song) } label: {
            Label(L("action_tag_editor"), systemImage: "tag")
        }
        Button { actions.onBlacklistFolder(song) } label: {
            Label(L("action_add_to_blacklist"), systemImage: "folder.badge.minus")
        }
    }
    Button { actions.onHideSong(song) } label: {
        Label(L("action_hide_song", fallback: "Hide song"), systemImage: "eye.slash")
    }
    if song.source == .sandbox {
        Button(role: .destructive) { actions.onDeleteSong(song) } label: {
            Label(L("action_delete_from_device"), systemImage: "trash")
        }
    }
}

/// Renders an item card in any of Metro Android's 6 `GridStyle` modes.
struct MetroGridCard: View {
    let song: Song?
    let title: String
    let subtitle: String
    let style: GridStyle
    let theme: MetroThemeColors
    var isSelected: Bool = false

    @State private var palette: ArtworkPalette?

    var body: some View {
        switch style {
        case .grid:
            VStack(alignment: .leading, spacing: 6) {
                artworkSquare(radius: 16)
                Text(title)
                    .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
            }
        case .card:
            VStack(alignment: .leading, spacing: 0) {
                artworkSquare(radius: 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(CustomFontManager.shared.font(size: 12))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(10)
            }
            .background(theme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
        case .coloredCard:
            let bg = palette.map { Color($0.backgroundColor) } ?? theme.cardSurface
            let fg1 = palette.map { Color($0.primaryTextColor) } ?? theme.textPrimary
            let fg2 = palette.map { Color($0.secondaryTextColor) } ?? theme.textSecondary
            VStack(alignment: .leading, spacing: 0) {
                artworkSquare(radius: 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                        .foregroundColor(fg1)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(CustomFontManager.shared.font(size: 12))
                        .foregroundColor(fg2)
                        .lineLimit(1)
                }
                .padding(10)
            }
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onAppear { loadPaletteIfNeeded() }
        case .circular:
            VStack(spacing: 8) {
                SongArtworkView(song: song, cornerRadius: 200, size: CGSize(width: 240, height: 240))
                    .aspectRatio(1, contentMode: .fit)
                Text(title)
                    .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                Text(subtitle)
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
            }
        case .image:
            ZStack(alignment: .bottom) {
                artworkSquare(radius: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                    .frame(height: 68)
                Text(title)
                    .font(CustomFontManager.shared.font(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(10)
            }
        case .gradientImage:
            ZStack(alignment: .bottom) {
                artworkSquare(radius: 16)
                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                Text(title)
                    .font(CustomFontManager.shared.font(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(10)
            }
        }
    }

    private func artworkSquare(radius: CGFloat) -> some View {
        ZStack {
            SongArtworkView(song: song, cornerRadius: radius, size: CGSize(width: 260, height: 260))
                .aspectRatio(1, contentMode: .fit)
            if isSelected {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(theme.accent.opacity(0.55))
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(theme.onAccent)
            }
        }
    }

    private func loadPaletteIfNeeded() {
        guard let song = song, palette == nil else { return }
        DispatchQueue.global(qos: .utility).async {
            let img = ArtworkPaletteExtractor.shared.artwork(for: song, targetSize: CGSize(width: 150, height: 150))
            let p = ArtworkPaletteExtractor.shared.extractPalette(from: img, cacheKey: song.id)
            DispatchQueue.main.async { self.palette = p }
        }
    }
}

/// Multi-select Contextual Action Bar matching Metro Android `MaterialCab`.
struct MultiSelectCABBar: View {
    let selectedCount: Int
    let theme: MetroThemeColors
    let onClose: () -> Void
    let onSelectAll: () -> Void
    let onPlayNext: () -> Void
    let onEnqueue: () -> Void
    let onAddToPlaylist: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
            }
            .buttonStyle(.plain)

            Text("\(selectedCount)")
                .font(CustomFontManager.shared.font(size: 18, weight: .bold))
                .foregroundColor(theme.textPrimary)

            Spacer()

            Button(action: onPlayNext) {
                Image(systemName: "text.insert")
                    .foregroundColor(theme.textPrimary)
            }
            Button(action: onEnqueue) {
                Image(systemName: "text.append")
                    .foregroundColor(theme.textPrimary)
            }
            Button(action: onAddToPlaylist) {
                Image(systemName: "text.badge.plus")
                    .foregroundColor(theme.textPrimary)
            }
            Button(action: onSelectAll) {
                Image(systemName: "checklist")
                    .foregroundColor(theme.textPrimary)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(theme.elevatedAccentSurface)
    }
}

/// Shuffle Floating Action Button anchored at bottom-trailing.
struct ShuffleFABOverlay: View {
    let theme: MetroThemeColors
    let action: () -> Void

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button(action: action) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(theme.onAccent)
                        .frame(width: 56, height: 56)
                        .background(theme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: .black.opacity(0.22), radius: 6, x: 0, y: 3)
                }
                .buttonStyle(MetroPressableStyle(scale: 0.90))
                .padding(.trailing, 16)
                .padding(.bottom, 16)
            }
        }
    }
}

/// Playlist 2x2 Artwork Collage matching Metro Android `PlaylistPreview`.
struct PlaylistCollageView: View {
    let songs: [Song]
    var cornerRadius: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let half = w / 2
            ZStack {
                if songs.isEmpty {
                    Color.gray.opacity(0.22)
                    Image(systemName: "music.note.list")
                        .font(.system(size: w * 0.3))
                        .foregroundColor(.gray.opacity(0.7))
                } else if songs.count < 4 {
                    SongArtworkView(song: songs.first, cornerRadius: 0, size: CGSize(width: 240, height: 240))
                } else {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            SongArtworkView(song: songs[0], cornerRadius: 0, size: CGSize(width: 140, height: 140))
                                .frame(width: half, height: half)
                            SongArtworkView(song: songs[1], cornerRadius: 0, size: CGSize(width: 140, height: 140))
                                .frame(width: half, height: half)
                        }
                        HStack(spacing: 0) {
                            SongArtworkView(song: songs[2], cornerRadius: 0, size: CGSize(width: 140, height: 140))
                                .frame(width: half, height: half)
                            SongArtworkView(song: songs[3], cornerRadius: 0, size: CGSize(width: 140, height: 140))
                                .frame(width: half, height: half)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
