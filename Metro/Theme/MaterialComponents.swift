import SwiftUI
import UIKit

/// Material 3 Slider matching `Widget.Retro.Slider`: 3pt track height, 6pt thumb radius, no floating bubble.
struct MetroSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var activeColor: Color
    var inactiveColor: Color
    var thumbRadius: CGFloat = 6
    var trackHeight: CGFloat = 3
    var onEditingChanged: ((Bool) -> Void)?

    @State private var isDragging = false

    private var normalized: Double {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let thumbX = CGFloat(normalized) * width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(inactiveColor)
                    .frame(height: trackHeight)
                Capsule()
                    .fill(activeColor)
                    .frame(width: max(0, thumbX), height: trackHeight)
                Circle()
                    .fill(activeColor)
                    .frame(width: thumbRadius * 2, height: thumbRadius * 2)
                    .scaleEffect(isDragging ? 1.25 : 1.0)
                    .position(x: max(thumbRadius, min(width - thumbRadius, thumbX)), y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged?(true)
                        }
                        let ratio = max(0, min(1, Double(drag.location.x / width)))
                        value = range.lowerBound + ratio * (range.upperBound - range.lowerBound)
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingChanged?(false)
                    }
            )
        }
        .frame(height: 28)
    }
}

/// Material 3 Play/Pause FAB respecting `circle_play_button` (false = MD3 rounded square, true = circle).
struct MetroPlayFAB: View {
    let isPlaying: Bool
    let isCircular: Bool
    let backgroundColor: Color
    let foregroundColor: Color
    var size: CGFloat = 56
    var iconSize: CGFloat = 24
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundColor(foregroundColor)
                .frame(width: size, height: size)
                .background(backgroundColor)
                .clipShape(RoundedRectangle(cornerRadius: isCircular ? size / 2 : 16, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
    }
}

/// Metro Android `PermissionItem` Outlined Button with leading icon and optional trailing granted check icon.
struct MetroOutlinedActionButton: View {
    let title: String
    let iconName: String
    let accentColor: Color
    let isGranted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: iconName)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                Spacer()
                if isGranted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(accentColor)
                }
            }
            .foregroundColor(accentColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(accentColor, lineWidth: 1.25)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Full-width Material 3 Filled Button (e.g., Welcome `Let's go` CTA).
struct MetroFilledButton: View {
    let title: String
    let backgroundColor: Color
    let foregroundColor: Color
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                .foregroundColor(isEnabled ? foregroundColor : foregroundColor.opacity(0.45))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(isEnabled ? backgroundColor : backgroundColor.opacity(0.30))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .disabled(!isEnabled)
        .buttonStyle(.plain)
    }
}

/// Circular progress ring around Play/Pause icon used in `MiniPlayerFragment`.
struct CircularProgressPlayButton: View {
    let progress: Double
    let isPlaying: Bool
    let accentColor: Color
    let iconColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(accentColor.opacity(0.20), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(1, progress))))
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(iconColor)
            }
            .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
    }
}

/// Reusable async album artwork view with placeholder matching Metro Android.
struct SongArtworkView: View {
    let song: Song?
    var cornerRadius: CGFloat = 8
    var contentMode: ContentMode = .fill
    var size: CGSize = CGSize(width: 240, height: 240)

    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.gray.opacity(0.22)
                if let img = image {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: max(18, min(geo.size.width, geo.size.height) * 0.36)))
                        .foregroundColor(.gray.opacity(0.65))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .onAppear { loadArtwork() }
        .onChange(of: song?.id) { _ in loadArtwork() }
    }

    private func loadArtwork() {
        guard let song = song else {
            image = nil
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = ArtworkPaletteExtractor.shared.artwork(for: song, targetSize: size)
            DispatchQueue.main.async {
                self.image = loaded
            }
        }
    }
}
