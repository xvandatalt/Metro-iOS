import SwiftUI

/// `REPLACE_COVER` synced lyrics view (`CoverLrcView` inside top/bottom fading edge).
struct CoverLyricsReplaceView: View {
    let lyrics: SynchronizedLyrics
    let currentTimeMs: Int64
    let activeColor: Color
    let inactiveColor: Color
    let onSeek: (Int64) -> Void
    let onOpenFull: () -> Void

    private var activeIndex: Int {
        lyrics.activeIndex(at: currentTimeMs, lookaheadMs: 300)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    Spacer().frame(height: 64)
                    ForEach(Array(lyrics.entries.enumerated()), id: \.offset) { idx, entry in
                        let isActive = (idx == activeIndex)
                        VStack(spacing: 4) {
                            Text(entry.text)
                                .font(CustomFontManager.shared.font(size: isActive ? 22 : 17, weight: isActive ? .bold : .medium))
                                .foregroundColor(isActive ? activeColor : inactiveColor)
                                .multilineTextAlignment(.center)
                            if let second = entry.secondText, !second.isEmpty {
                                Text(second)
                                    .font(CustomFontManager.shared.font(size: isActive ? 16 : 13, weight: .regular))
                                    .foregroundColor(isActive ? activeColor.opacity(0.85) : inactiveColor.opacity(0.75))
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(.horizontal, 16)
                        .id(idx)
                        .contentShape(Rectangle())
                        .onTapGesture { onSeek(entry.timeMs) }
                        .animation(.easeInOut(duration: 0.25), value: isActive)
                    }
                    Spacer().frame(height: 64)
                }
                .frame(maxWidth: .infinity)
            }
            .mask(
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .clear, location: 1.0)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .onChange(of: activeIndex) { newIdx in
                if newIdx >= 0 {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(newIdx, anchor: .center)
                    }
                }
            }
        }
        .onLongPressGesture { onOpenFull() }
    }
}

/// `OVER_COVER` two-line animated synced lyrics overlay (`CoverLyricsFragment`).
struct CoverLyricsOverlayView: View {
    let lyrics: SynchronizedLyrics
    let currentTimeMs: Int64
    let onTap: () -> Void

    private var activeIndex: Int {
        lyrics.activeIndex(at: currentTimeMs, lookaheadMs: 500)
    }

    var body: some View {
        let idx = activeIndex
        if idx >= 0 && idx < lyrics.entries.count {
            let currentText = lyrics.entries[idx].text
            let nextText = (idx + 1 < lyrics.entries.count) ? lyrics.entries[idx + 1].text : nil

            VStack(spacing: 4) {
                Text(currentText)
                    .font(CustomFontManager.shared.font(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .shadow(color: .black.opacity(0.8), radius: 6, x: 0, y: 2)
                    .lineLimit(2)
                if let next = nextText, !next.isEmpty {
                    Text(next)
                        .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.55), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.25), value: idx)
        }
    }
}

/// Full-Screen Synced & Plain Lyrics viewer + inline `.lrc` editor (`LyricsFragment.kt`).
struct FullLyricsView: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    @State private var showingEditor = false
    @State private var editorText = ""
    @State private var statusBanner: String?

    private var palette: ArtworkPalette { playback.currentPalette }
    private var bg: Color { Color(palette.backgroundColor) }
    private var fgPrimary: Color { Color(palette.primaryTextColor) }
    private var fgSecondary: Color { Color(palette.secondaryTextColor) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            bg.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack(spacing: 12) {
                    Button { presentationMode.wrappedValue.dismiss() } label: {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(fgPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(playback.currentSong?.title ?? "")
                            .font(CustomFontManager.shared.font(size: 17, weight: .bold))
                            .foregroundColor(fgPrimary)
                            .lineLimit(1)
                        Text(playback.currentSong?.artistName ?? "")
                            .font(CustomFontManager.shared.font(size: 13))
                            .foregroundColor(fgSecondary)
                            .lineLimit(1)
                    }
                    Spacer()

                    Button {
                        editorText = playback.currentLyrics.plainText ?? ""
                        showingEditor = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(fgPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .frame(height: 56)

                if let synced = playback.currentLyrics.synchronized, !synced.isEmpty {
                    CoverLyricsReplaceView(
                        lyrics: synced,
                        currentTimeMs: playback.currentTimeMs,
                        activeColor: fgPrimary,
                        inactiveColor: fgSecondary.opacity(0.6),
                        onSeek: { playback.seek(toMs: $0) },
                        onOpenFull: {}
                    )
                    .padding(.horizontal, 12)
                } else if let plain = playback.currentLyrics.plainText, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ScrollView {
                        Text(plain)
                            .font(CustomFontManager.shared.font(size: 18, weight: .medium))
                            .foregroundColor(fgPrimary)
                            .lineSpacing(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(24)
                    }
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "text.quote")
                            .font(.system(size: 44))
                            .foregroundColor(fgSecondary)
                        Text(l10n.string("no_lyrics_found"))
                            .font(CustomFontManager.shared.font(size: 18, weight: .semibold))
                            .foregroundColor(fgPrimary)
                        MetroOutlinedActionButton(
                            title: l10n.string("edit_synced_lyrics"),
                            iconName: "pencil",
                            accentColor: fgPrimary,
                            isGranted: false
                        ) {
                            editorText = ""
                            showingEditor = true
                        }
                        .frame(maxWidth: 240)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Compact playback bar at bottom of full-screen lyrics
                HStack(spacing: 24) {
                    Button { playback.playPreviousTrack() } label: {
                        Image(systemName: "backward.end.fill").font(.system(size: 22)).foregroundColor(fgPrimary)
                    }
                    Button { playback.togglePlayPause() } label: {
                        Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 46))
                            .foregroundColor(fgPrimary)
                    }
                    Button { playback.playNextTrack() } label: {
                        Image(systemName: "forward.end.fill").font(.system(size: 22)).foregroundColor(fgPrimary)
                    }
                }
                .padding(.vertical, 14)
            }
        }
        .onAppear {
            if prefs.isScreenOnLyrics {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = prefs.keepScreenOn
        }
        .sheet(isPresented: $showingEditor) {
            NavigationView {
                VStack(spacing: 12) {
                    TextEditor(text: $editorText)
                        .font(.system(.body, design: .monospaced))
                        .padding(10)
                    if let msg = statusBanner {
                        Text(msg).font(.caption).foregroundColor(.secondary)
                    }
                }
                .navigationTitle(l10n.string("edit_synced_lyrics"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(l10n.string("cancel")) { showingEditor = false }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(l10n.string("save")) {
                            if let song = playback.currentSong {
                                do {
                                    _ = try LyricsManager.saveSyncedLyrics(editorText, for: song)
                                    playback.reloadCurrentLyrics()
                                    showingEditor = false
                                } catch {
                                    statusBanner = error.localizedDescription
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
