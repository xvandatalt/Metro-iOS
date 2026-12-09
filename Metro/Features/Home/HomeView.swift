import SwiftUI

/// Exact port of Metro Android `HomeFragment` (`fragment_home.xml`, `user_image_layout.xml`,
/// `banner_image_layout.xml`, `abs_playlists.xml`, `item_suggestions.xml`, `HomeAdapter.kt`).
struct HomeView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @ObservedObject private var images = UserImagesStore.shared

    let theme: MetroThemeColors
    let onNavigateAlbum: (Album) -> Void
    let onNavigateArtist: (Artist) -> Void
    let onNavigateDetailList: (DetailListType) -> Void

    @State private var showingUserInfo = false
    @State private var refreshSpinAngle: Double = 0

    private var displayUserName: String {
        prefs.userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? l10n.string("user_name")
            : prefs.userName
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                // 1. Greeting & Profile / Banner Header (`HomeImageLayout`)
                if prefs.isHomeBanner {
                    bannerHeader
                } else {
                    compactProfileHeader
                }

                // 2. Quick Actions 2x2 Grid (`abs_playlists.xml`)
                quickActionsGrid
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                // 3. Suggestions Mosaic (`item_suggestions.xml`: 4:2:4 top row + 5 bottom row)
                if prefs.showHomeSuggestions && library.suggestions.count >= 8 {
                    suggestionsMosaic
                }

                // 4. Dynamic Horizontal Sections (`HomeAdapter`)
                ForEach(library.homeSections) { section in
                    homeSectionRow(section)
                }

                Spacer(minLength: 24)
            }
            .padding(.top, 4)
        }
        .background(theme.surface)
        .sheet(isPresented: $showingUserInfo) {
            UserInfoView(theme: theme)
                .environmentObject(prefs)
                .environmentObject(l10n)
        }
    }

    // MARK: - Profile Headers

    private var compactProfileHeader: some View {
        HStack(spacing: 16) {
            userAvatarView
                .onTapGesture { showingUserInfo = true }

            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.string(library.greetingKey()))
                    .font(CustomFontManager.shared.font(size: 14, weight: .regular))
                    .foregroundColor(theme.textSecondary)
                Text(displayUserName)
                    .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var bannerHeader: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let banner = images.bannerImage {
                    Image(uiImage: banner)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(
                        colors: [theme.accent.opacity(0.75), theme.accent.opacity(0.25)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(21.0 / 10.0, contentMode: .fill)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 68)

            HStack(spacing: 14) {
                userAvatarView
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.string(library.greetingKey()))
                        .font(CustomFontManager.shared.font(size: 13))
                        .foregroundColor(.white.opacity(0.88))
                    Text(displayUserName)
                        .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .onTapGesture { showingUserInfo = true }
    }

    private var userAvatarView: some View {
        Group {
            if let img = images.profileImage {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Circle().fill(theme.badgeCircleFill)
                    Image(systemName: "person.fill")
                        .font(.system(size: 18))
                        .foregroundColor(theme.accent)
                }
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(Circle())
    }

    // MARK: - 2x2 Quick Actions (`abs_playlists.xml`)

    private var quickActionsGrid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                homeQuickActionButton(title: l10n.string("history_label"), icon: "clock.arrow.circlepath") {
                    onNavigateDetailList(.history)
                }
                homeQuickActionButton(title: l10n.string("last_added"), icon: "plus.square.on.square") {
                    onNavigateDetailList(.lastAdded)
                }
            }
            HStack(spacing: 12) {
                homeQuickActionButton(title: l10n.string("my_top_tracks"), icon: "chart.line.uptrend.xyaxis") {
                    onNavigateDetailList(.topPlayed)
                }
                homeQuickActionButton(title: l10n.string("action_shuffle_all"), icon: "shuffle") {
                    playback.openAndShuffleQueue(library.songs)
                }
            }
        }
    }

    private func homeQuickActionButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(theme.accent)
                Text(title)
                    .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .background(theme.elevatedAccentSurface)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(MetroPressableStyle(scale: 0.95))
    }

    // MARK: - Suggestions Mosaic (`item_suggestions.xml`)

    private var suggestionsMosaic: some View {
        let items = Array(library.suggestions.prefix(8))
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(l10n.string("suggestion_songs"))
                    .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                    .foregroundColor(theme.textPrimary)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                        refreshSpinAngle += 360
                        library.refreshSuggestionsAndHome()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(theme.accent)
                        .rotationEffect(.degrees(refreshSpinAngle))
                        .padding(6)
                }
                .buttonStyle(MetroPressableStyle(scale: 0.86))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            GeometryReader { geo in
                let totalW = geo.size.width - 16
                let gap: CGFloat = 6
                let unit = max(1, (totalW - gap * 4) / 10.0)
                let bigSide = unit * 4 + gap
                let smallSide = unit * 2

                VStack(spacing: gap) {
                    // Top Row: 4 : 2 (stacked) : 4
                    HStack(spacing: gap) {
                        // Left: "New Music Mix" accent tile
                        Button {
                            playback.openQueue(items, startIndex: 0, autoPlay: true)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(theme.accent.opacity(0.14))
                                Text(l10n.string("new_music_mix", fallback: "New Music Mix"))
                                    .font(CustomFontManager.shared.font(size: 22, weight: .bold))
                                    .foregroundColor(theme.accent)
                                    .multilineTextAlignment(.leading)
                                    .padding(12)
                            }
                            .frame(width: bigSide, height: bigSide)
                        }
                        .buttonStyle(.plain)

                        // Middle: 2 stacked small squares (song 0 & song 2)
                        VStack(spacing: gap) {
                            mosaicArtTile(song: items[0], size: smallSide)
                            mosaicArtTile(song: items[2], size: smallSide)
                        }
                        .frame(width: smallSide)

                        // Right: large square (song 1)
                        mosaicArtTile(song: items[1], size: bigSide)
                    }

                    // Bottom Row: 5 equal small squares (songs 3..7)
                    HStack(spacing: gap) {
                        ForEach(3..<8, id: \.self) { idx in
                            mosaicArtTile(song: items[idx], size: smallSide)
                        }
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(height: (UIScreen.main.bounds.width - 40) * 0.62)
            .padding(.horizontal, 8)
        }
    }

    private func mosaicArtTile(song: Song, size: CGFloat) -> some View {
        Button {
            playback.playNext([song])
            playback.playNextTrack()
        } label: {
            SongArtworkView(song: song, cornerRadius: 16, size: CGSize(width: 240, height: 240))
                .frame(width: size, height: size)
        }
        .buttonStyle(MetroPressableStyle(scale: 0.94))
    }

    // MARK: - Dynamic Horizontal Home Sections

    @ViewBuilder
    private func homeSectionRow(_ section: HomeSection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                switch section.kind {
                case .topArtists: onNavigateDetailList(.topArtists)
                case .topAlbums: onNavigateDetailList(.topAlbums)
                case .recentArtists: onNavigateDetailList(.recentArtists)
                case .recentAlbums: onNavigateDetailList(.recentAlbums)
                case .favorites: onNavigateDetailList(.favorites)
                }
            } label: {
                HStack {
                    Text(l10n.string(section.titleKey))
                        .font(CustomFontManager.shared.font(size: 20, weight: .bold))
                        .foregroundColor(theme.textPrimary)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(theme.accent)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    switch section.kind {
                    case .topArtists, .recentArtists:
                        ForEach(section.artists) { artist in
                            Button { onNavigateArtist(artist) } label: {
                                homeArtistCard(artist)
                            }
                            .buttonStyle(.plain)
                        }
                    case .topAlbums, .recentAlbums:
                        ForEach(section.albums) { album in
                            Button { onNavigateAlbum(album) } label: {
                                homeAlbumCard(album)
                            }
                            .buttonStyle(.plain)
                        }
                    case .favorites:
                        ForEach(Array(section.songs.enumerated()), id: \.element.id) { idx, song in
                            Button {
                                playback.openQueue(section.songs, startIndex: idx, autoPlay: true)
                            } label: {
                                favoritePortraitCard(song)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func homeArtistCard(_ artist: Artist) -> some View {
        let isCircular = prefs.homeArtistGridStyle == .circular
        return VStack(spacing: 8) {
            SongArtworkView(
                song: artist.representativeSong,
                cornerRadius: isCircular ? 72 : 16,
                size: CGSize(width: 240, height: 240)
            )
            .frame(width: 144, height: 144)

            Text(artist.name)
                .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                .foregroundColor(theme.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: 144)
        }
    }

    private func homeAlbumCard(_ album: Album) -> some View {
        let isCircular = prefs.homeAlbumGridStyle == .circular
        return VStack(alignment: .leading, spacing: 6) {
            SongArtworkView(
                song: album.representativeSong,
                cornerRadius: isCircular ? 72 : 16,
                size: CGSize(width: 240, height: 240)
            )
            .frame(width: 148, height: 148)

            Text(album.title)
                .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                .foregroundColor(theme.textPrimary)
                .lineLimit(1)
                .frame(width: 148, alignment: .leading)
            Text(album.artistName)
                .font(CustomFontManager.shared.font(size: 12))
                .foregroundColor(theme.textSecondary)
                .lineLimit(1)
                .frame(width: 148, alignment: .leading)
        }
    }

    /// Exact port of `item_favourite_card.xml` (156x200pt 3:4 portrait card, 12pt radius, bottom scrim + bold white 2-line title).
    private func favoritePortraitCard(_ song: Song) -> some View {
        ZStack(alignment: .bottomLeading) {
            SongArtworkView(song: song, cornerRadius: 12, size: CGSize(width: 260, height: 320))
                .frame(width: 150, height: 196)

            LinearGradient(
                colors: [.clear, .black.opacity(0.75)],
                startPoint: .center,
                endPoint: .bottom
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(song.title)
                .font(CustomFontManager.shared.font(size: 14, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(2)
                .padding(12)
        }
        .frame(width: 150, height: 196)
    }
}
