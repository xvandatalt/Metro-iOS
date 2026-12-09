import SwiftUI

struct SongTagEditorView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let song: Song
    let theme: MetroThemeColors

    @State private var title = ""
    @State private var album = ""
    @State private var artist = ""
    @State private var albumArtist = ""
    @State private var genre = ""
    @State private var year = ""
    @State private var trackNumber = ""
    @State private var discNumber = ""
    @State private var composer = ""
    @State private var lyrics = ""
    @State private var artwork: UIImage?
    @State private var removeArtwork = false
    @State private var pickingCover = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    if song.isReadOnly {
                        Text(l10n.string("itunes_readonly_notice"))
                            .font(CustomFontManager.shared.font(size: 13))
                            .foregroundColor(.orange)
                            .padding(12)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Cover art preview
                    VStack(spacing: 10) {
                        Group {
                            if let img = artwork, !removeArtwork {
                                Image(uiImage: img)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                ZStack {
                                    Color.gray.opacity(0.22)
                                    Image(systemName: "photo")
                                        .font(.system(size: 36))
                                        .foregroundColor(.gray)
                                }
                            }
                        }
                        .frame(width: 180, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .onTapGesture { if !song.isReadOnly { pickingCover = true } }

                        if !song.isReadOnly {
                            HStack(spacing: 16) {
                                Button(l10n.string("pick_from_local_storage", fallback: "Choose cover")) {
                                    pickingCover = true
                                }
                                .font(CustomFontManager.shared.font(size: 13, weight: .semibold))
                                .foregroundColor(theme.accent)

                                Button(l10n.string("delete_action", fallback: "Delete")) {
                                    artwork = nil
                                    removeArtwork = true
                                }
                                .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                                .foregroundColor(.red)
                            }
                        }
                    }

                    tagField(l10n.string("song"), text: $title)
                    tagField(l10n.string("album"), text: $album)
                    tagField(l10n.string("artist"), text: $artist)
                    tagField(l10n.string("album_artist"), text: $albumArtist)
                    tagField(l10n.string("genre"), text: $genre)
                    HStack(spacing: 12) {
                        tagField(l10n.string("year"), text: $year)
                        tagField(l10n.string("track_hint", fallback: "Track #"), text: $trackNumber)
                        tagField(l10n.string("disc_hint", fallback: "Disc #"), text: $discNumber)
                    }
                    tagField(l10n.string("composer"), text: $composer)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.string("lyrics"))
                            .font(CustomFontManager.shared.font(size: 12, weight: .semibold))
                            .foregroundColor(theme.textSecondary)
                        TextEditor(text: $lyrics)
                            .frame(minHeight: 110)
                            .padding(8)
                            .background(theme.cardSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if let err = errorMessage {
                        Text(err)
                            .font(CustomFontManager.shared.font(size: 13))
                            .foregroundColor(.red)
                    }

                    if !song.isReadOnly {
                        MetroFilledButton(
                            title: isSaving ? "..." : l10n.string("save"),
                            backgroundColor: theme.accent,
                            foregroundColor: theme.onAccent,
                            isEnabled: !isSaving
                        ) {
                            saveChanges()
                        }
                    }
                }
                .padding(16)
            }
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("action_tag_editor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("cancel")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .onAppear {
            title = song.title
            album = song.albumName
            artist = song.artistName
            albumArtist = song.albumArtist
            genre = song.genreName
            year = song.year > 0 ? "\(song.year)" : ""
            trackNumber = song.trackNumber > 0 ? "\(song.trackNumber)" : ""
            discNumber = song.discNumber > 0 ? "\(song.discNumber)" : ""
            composer = song.composer
            lyrics = LyricsManager.loadLyrics(for: song).plainText ?? ""
            artwork = ArtworkPaletteExtractor.shared.artwork(for: song, targetSize: CGSize(width: 600, height: 600))
        }
        .sheet(isPresented: $pickingCover) {
            PhotoPickerView { img in
                if let img = img {
                    artwork = img
                    removeArtwork = false
                }
            }
        }
    }

    private func tagField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(CustomFontManager.shared.font(size: 12, weight: .semibold))
                .foregroundColor(theme.textSecondary)
            TextField(label, text: text)
                .font(CustomFontManager.shared.font(size: 15))
                .padding(12)
                .background(theme.cardSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .disabled(song.isReadOnly)
        }
    }

    private func saveChanges() {
        isSaving = true
        errorMessage = nil
        let payload = EditableAudioTags(
            title: title,
            album: album,
            artist: artist,
            albumArtist: albumArtist,
            genre: genre,
            year: year,
            trackNumber: trackNumber,
            discNumber: discNumber,
            composer: composer,
            lyrics: lyrics,
            artworkImage: artwork,
            removeArtwork: removeArtwork
        )
        AudioTagEngine.saveTags(payload, for: song) { result in
            isSaving = false
            switch result {
            case .success:
                library.rescan()
                presentationMode.wrappedValue.dismiss()
            case .failure(let err):
                errorMessage = err.localizedDescription
            }
        }
    }
}
