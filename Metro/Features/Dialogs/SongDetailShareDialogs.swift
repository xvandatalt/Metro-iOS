import SwiftUI
import UIKit

struct SongDetailDialog: View {
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let song: Song
    let theme: MetroThemeColors

    var body: some View {
        NavigationView {
            List {
                detailRow(l10n.string("label_file_name"), (song.dataPath as NSString).lastPathComponent)
                detailRow(l10n.string("label_file_path"), song.dataPath)
                detailRow(l10n.string("music_sources_title"), song.source == .iTunes ? l10n.string("source_itunes") : l10n.string("source_documents"))
                if song.fileSizeBytes > 0 {
                    let mb = Double(song.fileSizeBytes) / (1024.0 * 1024.0)
                    detailRow(l10n.string("label_file_size"), String(format: "%.2f MB", mb))
                }
                if !song.fileFormat.isEmpty {
                    detailRow(l10n.string("label_file_format"), song.fileFormat)
                }
                detailRow(l10n.string("label_track_length"), TimeFormatter.formatMs(song.durationMs))
                if song.bitrateKbps > 0 {
                    detailRow(l10n.string("label_bit_rate"), "\(song.bitrateKbps) kb/s")
                }
                if song.sampleRateHz > 0 {
                    detailRow(l10n.string("label_sampling_rate"), "\(song.sampleRateHz) Hz")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(l10n.string("action_details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(CustomFontManager.shared.font(size: 12, weight: .semibold))
                .foregroundColor(theme.accent)
            Text(value)
                .font(CustomFontManager.shared.font(size: 14))
                .foregroundColor(theme.textPrimary)
        }
        .padding(.vertical, 2)
    }
}

struct SongShareDialog: View {
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.presentationMode) var presentationMode

    let song: Song
    let theme: MetroThemeColors
    @State private var shareItems: [Any]?

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                if song.source == .sandbox, let url = song.fileURL {
                    MetroOutlinedActionButton(
                        title: l10n.string("the_audio_file"),
                        iconName: "doc.fill",
                        accentColor: theme.accent,
                        isGranted: false
                    ) {
                        shareItems = [url]
                    }
                }

                MetroOutlinedActionButton(
                    title: l10n.string("i_am_listening"),
                    iconName: "text.quote",
                    accentColor: theme.accent,
                    isGranted: false
                ) {
                    shareItems = [l10n.format("currently_listening_to_x_by_x", song.title, song.artistName)]
                }

                MetroOutlinedActionButton(
                    title: l10n.string("share_to_stories"),
                    iconName: "sparkles.rectangle.stack",
                    accentColor: theme.accent,
                    isGranted: false
                ) {
                    if let storyImg = renderStoryCard(for: song) {
                        shareItems = [storyImg]
                    }
                }

                Spacer()
            }
            .padding(16)
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("action_share"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let items = shareItems {
                ActivityShareSheet(items: items)
            }
        }
    }

    /// Port of Android `ShareInstagramStory`: gradient card (dominant palette -> black) with artwork, title & artist.
    private func renderStoryCard(for song: Song) -> UIImage? {
        let size = CGSize(width: 1080, height: 1920)
        let art = ArtworkPaletteExtractor.shared.artwork(for: song, targetSize: CGSize(width: 720, height: 720))
        let palette = ArtworkPaletteExtractor.shared.extractPalette(from: art, cacheKey: song.id)

        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [palette.backgroundColor.cgColor, UIColor.black.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }

            let cardRect = CGRect(x: 140, y: 460, width: 800, height: 800)
            let path = UIBezierPath(roundedRect: cardRect, cornerRadius: 48)
            cg.saveGState()
            path.addClip()
            if let art = art {
                art.draw(in: cardRect)
            } else {
                UIColor.darkGray.setFill()
                cg.fill(cardRect)
            }
            cg.restoreGState()

            let titleAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 54),
                .foregroundColor: UIColor.white
            ]
            let artistAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 38, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.78)
            ]
            (song.title as NSString).draw(in: CGRect(x: 140, y: 1310, width: 800, height: 140), withAttributes: titleAttr)
            (song.artistName as NSString).draw(in: CGRect(x: 140, y: 1440, width: 800, height: 80), withAttributes: artistAttr)

            let badgeAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 32),
                .foregroundColor: UIColor.white.withAlphaComponent(0.6)
            ]
            ("Metro" as NSString).draw(at: CGPoint(x: 140, y: 1740), withAttributes: badgeAttr)
        }
    }
}
