import SwiftUI

// MARK: - Sleep Timer Dialog (`SleepTimerDialog.kt`)

struct SleepTimerDialog: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors
    @State private var minutes: Double = 30
    @State private var finishLastSong: Bool = false

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                if playback.sleepTimerEndDate != nil {
                    VStack(spacing: 8) {
                        Image(systemName: "moon.zzz.fill")
                            .font(.system(size: 42))
                            .foregroundColor(theme.accent)
                        Text(formatSeconds(playback.sleepTimerRemainingSeconds))
                            .font(CustomFontManager.shared.font(size: 36, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                        if prefs.sleepTimerFinishLastSong {
                            Text(l10n.string("sleep_timer_finish_current_music"))
                                .font(CustomFontManager.shared.font(size: 13))
                                .foregroundColor(theme.textSecondary)
                        }
                    }
                    .padding(.vertical, 20)

                    MetroFilledButton(title: l10n.string("action_cancel"), backgroundColor: .red, foregroundColor: .white) {
                        playback.cancelSleepTimer()
                        presentationMode.wrappedValue.dismiss()
                    }
                } else {
                    VStack(spacing: 12) {
                        Text("\(Int(minutes)) min")
                            .font(CustomFontManager.shared.font(size: 32, weight: .bold))
                            .foregroundColor(theme.accent)

                        MetroSlider(
                            value: $minutes,
                            range: 1...100,
                            activeColor: theme.accent,
                            inactiveColor: theme.accent.opacity(0.24)
                        )

                        Toggle(l10n.string("sleep_timer_finish_current_music"), isOn: $finishLastSong)
                            .font(CustomFontManager.shared.font(size: 15))
                            .tint(theme.accent)
                            .padding(.top, 8)
                    }

                    MetroFilledButton(title: l10n.string("action_set"), backgroundColor: theme.accent, foregroundColor: theme.onAccent) {
                        playback.startSleepTimer(minutes: Int(minutes), finishLastSong: finishLastSong)
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                Spacer()
            }
            .padding(20)
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("action_sleep_timer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .onAppear {
            minutes = Double(max(1, min(100, prefs.lastSleepTimerMinutes)))
            finishLastSong = prefs.sleepTimerFinishLastSong
        }
    }

    private func formatSeconds(_ total: Int) -> String {
        let m = max(0, total) / 60
        let s = max(0, total) % 60
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - Playback Speed & Pitch Dialog (`PlaybackSpeedDialog.kt`)

struct PlaybackSpeedDialog: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors
    @State private var speed: Double = 1.0
    @State private var pitch: Double = 1.0
    @State private var originalSpeed: Float = 1.0
    @State private var originalPitch: Float = 1.0

    private var semitonesDisplay: String {
        let st = 12.0 * log2(max(0.5, snapped(pitch)))
        if abs(st) < 0.05 { return "0.0 st" }
        return String(format: "%+.1f st", st)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(l10n.string("playback_speed", fallback: "Speed"))
                            .font(CustomFontManager.shared.font(size: 15, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Text(String(format: "%.2fx", snapped(speed)))
                            .font(CustomFontManager.shared.font(size: 15, weight: .bold))
                            .foregroundColor(theme.accent)
                    }
                    MetroSlider(value: $speed, range: 0.25...4.0, activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24))
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(l10n.string("playback_pitch", fallback: "Pitch"))
                            .font(CustomFontManager.shared.font(size: 15, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Text("\(String(format: "%.2fx", snapped(pitch))) (\(semitonesDisplay))")
                            .font(CustomFontManager.shared.font(size: 15, weight: .bold))
                            .foregroundColor(theme.accent)
                    }
                    MetroSlider(value: $pitch, range: 0.5...2.0, activeColor: theme.accent, inactiveColor: theme.accent.opacity(0.24))
                }

                HStack(spacing: 12) {
                    MetroOutlinedActionButton(title: l10n.string("reset_action"), iconName: "arrow.counterclockwise", accentColor: theme.accent, isGranted: false) {
                        speed = 1.0
                        pitch = 1.0
                        applyLive()
                    }
                    MetroFilledButton(title: l10n.string("save"), backgroundColor: theme.accent, foregroundColor: theme.onAccent) {
                        applyLive()
                        presentationMode.wrappedValue.dismiss()
                    }
                }

                Spacer()
            }
            .padding(20)
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("playback_settings", fallback: "Playback speed"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("cancel")) {
                        prefs.playbackSpeed = originalSpeed
                        prefs.playbackPitch = originalPitch
                        playback.applyAudioSettings()
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .onAppear {
            originalSpeed = prefs.playbackSpeed
            originalPitch = prefs.playbackPitch
            speed = Double(prefs.playbackSpeed)
            pitch = Double(prefs.playbackPitch)
        }
        .onChange(of: speed) { _ in applyLive() }
        .onChange(of: pitch) { _ in applyLive() }
    }

    private func applyLive() {
        prefs.playbackSpeed = Float(snapped(speed))
        prefs.playbackPitch = Float(snapped(pitch))
        playback.applyAudioSettings()
    }

    private func snapped(_ v: Double) -> Double {
        (v * 20.0).rounded() / 20.0
    }
}

// MARK: - Bookmarks Dialog (`BookmarksDialog.kt` — Fork Feature)

struct BookmarksDialog: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var l10n: LocalizationManager
    @ObservedObject private var store = PlaybackPositionStore.shared
    @Environment(\.presentationMode) var presentationMode

    let song: Song
    let theme: MetroThemeColors

    private var trackBookmarks: [PlaybackBookmark] {
        store.bookmarks(for: song.dataPath)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                MetroOutlinedActionButton(
                    title: "\(l10n.string("add_bookmark", fallback: "Add bookmark")) (\(TimeFormatter.formatMs(playback.currentTimeMs)))",
                    iconName: "bookmark.fill",
                    accentColor: theme.accent,
                    isGranted: false
                ) {
                    _ = store.addBookmark(songPath: song.dataPath, positionMs: playback.currentTimeMs)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                if trackBookmarks.isEmpty {
                    Text(l10n.string("empty"))
                        .font(CustomFontManager.shared.font(size: 15))
                        .foregroundColor(theme.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(trackBookmarks) { bm in
                            Button {
                                playback.seek(toMs: bm.positionMs)
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "bookmark.fill")
                                        .foregroundColor(theme.accent)
                                    Text(TimeFormatter.formatMs(bm.positionMs))
                                        .font(CustomFontManager.shared.font(size: 16, weight: .semibold))
                                        .foregroundColor(theme.textPrimary)
                                    Spacer()
                                    Image(systemName: "play.circle")
                                        .foregroundColor(theme.textSecondary)
                                }
                            }
                            .listRowBackground(theme.surface)
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                store.removeBookmark(trackBookmarks[idx])
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("action_bookmarks", fallback: "Bookmarks"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !trackBookmarks.isEmpty {
                        Button(l10n.string("action_clear", fallback: "Clear")) {
                            store.clearBookmarks(for: song.dataPath)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Built-in 10-Band Equalizer Dialog (`AVAudioUnitEQ`)

struct EqualizerDialog: View {
    @EnvironmentObject var playback: PlaybackController
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors

    private let labels = ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    private let presets: [(name: String, gains: [Float])] = [
        ("Flat", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("Bass Boost", [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
        ("Treble Boost", [0, 0, 0, 0, 0, 1, 3, 5, 6, 6]),
        ("Vocal", [-2, -1, 0, 2, 4, 4, 3, 1, 0, -1]),
        ("Rock", [4, 3, 2, 0, -1, 0, 2, 3, 4, 4]),
        ("Pop", [-1, 1, 3, 4, 3, 0, -1, -1, 1, 2]),
        ("Jazz", [3, 2, 1, 2, -1, -1, 0, 1, 2, 3])
    ]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 18) {
                    Toggle(l10n.string("equalizer_enabled"), isOn: $prefs.equalizerEnabled)
                        .font(CustomFontManager.shared.font(size: 16, weight: .semibold))
                        .tint(theme.accent)
                        .padding(.horizontal, 16)
                        .onChange(of: prefs.equalizerEnabled) { _ in playback.applyAudioSettings() }

                    // Presets strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(presets, id: \.name) { preset in
                                Button {
                                    prefs.equalizerBandsDb = preset.gains
                                    prefs.equalizerEnabled = true
                                    playback.applyAudioSettings()
                                } label: {
                                    Text(preset.name)
                                        .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                                        .foregroundColor(theme.textPrimary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(theme.elevatedAccentSurface)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // 10 Band Sliders
                    VStack(spacing: 12) {
                        ForEach(0..<10, id: \.self) { idx in
                            HStack(spacing: 12) {
                                Text(labels[idx])
                                    .font(CustomFontManager.shared.font(size: 12, weight: .semibold))
                                    .foregroundColor(theme.textSecondary)
                                    .frame(width: 34, alignment: .leading)

                                MetroSlider(
                                    value: Binding(
                                        get: { Double(prefs.equalizerBandsDb[idx]) },
                                        set: { newVal in
                                            var arr = prefs.equalizerBandsDb
                                            arr[idx] = Float(newVal)
                                            prefs.equalizerBandsDb = arr
                                            playback.applyAudioSettings()
                                        }
                                    ),
                                    range: -12.0...12.0,
                                    activeColor: theme.accent,
                                    inactiveColor: theme.accent.opacity(0.24)
                                )

                                Text(String(format: "%+.0f dB", prefs.equalizerBandsDb[idx]))
                                    .font(CustomFontManager.shared.font(size: 12))
                                    .foregroundColor(theme.textPrimary)
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .opacity(prefs.equalizerEnabled ? 1.0 : 0.45)

                    MetroOutlinedActionButton(title: l10n.string("equalizer_reset"), iconName: "arrow.counterclockwise", accentColor: theme.accent, isGranted: false) {
                        prefs.equalizerBandsDb = Array(repeating: 0, count: 10)
                        playback.applyAudioSettings()
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 16)
            }
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("equalizer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}
