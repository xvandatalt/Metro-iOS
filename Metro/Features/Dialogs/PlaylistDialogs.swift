import SwiftUI
import UniformTypeIdentifiers
import MediaPlayer

struct CreatePlaylistDialog: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors
    var initialSongs: [Song] = []
    @State private var name: String = ""

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                TextField(l10n.string("playlist_name_empty"), text: $name)
                    .font(CustomFontManager.shared.font(size: 16))
                    .padding(14)
                    .background(theme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                MetroFilledButton(
                    title: l10n.string("create_action"),
                    backgroundColor: theme.accent,
                    foregroundColor: theme.onAccent,
                    isEnabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    library.createPlaylist(name: name, songs: initialSongs)
                    presentationMode.wrappedValue.dismiss()
                }
                Spacer()
            }
            .padding(16)
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("new_playlist_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("cancel")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}

struct AddToPlaylistDialog: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let songs: [Song]
    let theme: MetroThemeColors
    @State private var showingCreate = false

    var body: some View {
        NavigationView {
            List {
                Button {
                    showingCreate = true
                } label: {
                    Label(l10n.string("action_new_playlist"), systemImage: "plus.circle.fill")
                        .font(CustomFontManager.shared.font(size: 15, weight: .semibold))
                        .foregroundColor(theme.accent)
                }
                .listRowBackground(theme.surface)

                ForEach(library.playlists) { pl in
                    Button {
                        library.addSongs(songs, to: pl)
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        HStack {
                            Image(systemName: "music.note.list")
                                .foregroundColor(theme.textSecondary)
                            Text(pl.name)
                                .font(CustomFontManager.shared.font(size: 15))
                                .foregroundColor(theme.textPrimary)
                            Spacer()
                            Text("\(pl.songIds.count)")
                                .font(CustomFontManager.shared.font(size: 13))
                                .foregroundColor(theme.textSecondary)
                        }
                    }
                    .listRowBackground(theme.surface)
                }
            }
            .listStyle(.plain)
            .background(theme.surface)
            .navigationTitle(l10n.string("add_playlist_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("cancel")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreatePlaylistDialog(theme: theme, initialSongs: songs)
                .environmentObject(library)
                .environmentObject(l10n)
        }
    }
}

struct ImportPlaylistDialog: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors
    @State private var showingFilePicker = false
    @State private var statusMessage: String?

    var body: some View {
        NavigationView {
            VStack(spacing: 14) {
                MetroOutlinedActionButton(
                    title: l10n.string("import_from_files"),
                    iconName: "doc.text",
                    accentColor: theme.accent,
                    isGranted: false
                ) {
                    showingFilePicker = true
                }

                MetroOutlinedActionButton(
                    title: l10n.string("import_from_itunes"),
                    iconName: "music.note.list",
                    accentColor: theme.accent,
                    isGranted: false
                ) {
                    importITunesPlaylists()
                }

                if let msg = statusMessage {
                    Text(msg)
                        .font(CustomFontManager.shared.font(size: 13))
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }

                Spacer()
            }
            .padding(16)
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("import_playlist"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .sheet(isPresented: $showingFilePicker) {
            DocumentPickerView(contentTypes: [.item], allowsMultipleSelection: false) { urls in
                guard let url = urls.first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let content = try? String(contentsOf: url, encoding: .utf8) {
                    let paths = PlaylistFileImporter.parsePaths(content: content, fileExtension: url.pathExtension)
                    let matched = PlaylistFileImporter.matchSongs(entries: paths, library: library.songs)
                    let plName = url.deletingPathExtension().lastPathComponent
                    if !matched.isEmpty {
                        if let existing = library.playlists.first(where: { $0.name.lowercased() == plName.lowercased() }) {
                            library.addSongs(matched, to: existing)
                        } else {
                            library.createPlaylist(name: plName, songs: matched)
                        }
                        statusMessage = "\(plName): \(matched.count) \(l10n.string("songs").lowercased())"
                    } else {
                        statusMessage = l10n.string("no_songs")
                    }
                }
            }
        }
    }

    private func importITunesPlaylists() {
        guard LibraryScanner.shared.iTunesAuthorizationStatus == .authorized else {
            statusMessage = l10n.string("permission_external_storage_denied")
            return
        }
        let query = MPMediaQuery.playlists()
        guard let collections = query.collections as? [MPMediaPlaylist] else { return }
        let byId = library.songsById
        var importedCount = 0
        for pl in collections {
            let name = pl.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { continue }
            let matched = pl.items.compactMap { byId["itunes:\($0.persistentID)"] }
            guard !matched.isEmpty else { continue }
            if let existing = library.playlists.first(where: { $0.name == name }) {
                library.addSongs(matched, to: existing)
            } else {
                library.createPlaylist(name: name, songs: matched)
            }
            importedCount += 1
        }
        statusMessage = "\(importedCount) \(l10n.string("playlists").lowercased())"
    }
}
