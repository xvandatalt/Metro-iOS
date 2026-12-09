import Foundation
import UIKit
import MediaPlayer
import AVFoundation

struct ArtworkPalette: Equatable {
    let backgroundColor: UIColor
    let primaryTextColor: UIColor
    let secondaryTextColor: UIColor
    let actionBarColor: UIColor

    static let fallback = ArtworkPalette(
        backgroundColor: UIColor(hex: 0x101010),
        primaryTextColor: UIColor(hex: 0x959595),
        secondaryTextColor: UIColor(hex: 0x7B7B7B),
        actionBarColor: UIColor(hex: 0x262626)
    )
}

/// Port of Metro Android's `MediaNotificationProcessor.java`:
/// Resizes to max 150x150, extracts dominant non-B/W background from left 50%,
/// foreground from right 60% with >= 10 deg hue separation, enforces WCAG >= 4.5:1.
final class ArtworkPaletteExtractor {
    static let shared = ArtworkPaletteExtractor()

    private let paletteCache = NSCache<NSString, PaletteBox>()
    private let imageCache = NSCache<NSString, UIImage>()

    private final class PaletteBox: NSObject {
        let value: ArtworkPalette
        init(_ value: ArtworkPalette) { self.value = value }
    }

    private init() {
        paletteCache.countLimit = 300
        imageCache.countLimit = 150
        imageCache.totalCostLimit = 64 * 1024 * 1024
    }

    func extractPalette(from image: UIImage?, cacheKey: String? = nil) -> ArtworkPalette {
        if let key = cacheKey as NSString?, let cached = paletteCache.object(forKey: key) {
            return cached.value
        }
        guard let cgImage = image?.cgImage else {
            return .fallback
        }

        let targetSize = scaledSize(width: cgImage.width, height: cgImage.height, maxArea: 150 * 150)
        guard let pixels = rgbaPixels(from: cgImage, width: targetSize.width, height: targetSize.height) else {
            return .fallback
        }

        let w = targetSize.width
        let h = targetSize.height
        let leftMaxX = max(1, Int(Double(w) * 0.5))
        let rightMinX = min(w - 1, Int(Double(w) * 0.4))

        let bgColor = dominantColor(in: pixels, width: w, height: h, xRange: 0..<leftMaxX, avoidHue: nil)
            ?? dominantColor(in: pixels, width: w, height: h, xRange: 0..<w, avoidHue: nil, allowGrayscale: true)
            ?? UIColor(hex: 0x101010)

        var bgH: CGFloat = 0, bgS: CGFloat = 0, bgL: CGFloat = 0
        bgColor.toHSL(&bgH, &bgS, &bgL)

        let rawFg = dominantColor(in: pixels, width: w, height: h, xRange: rightMinX..<w, avoidHue: bgH)
            ?? (bgColor.isLightColor ? UIColor(hex: 0x1A1A1A) : .white)

        let primaryText = rawFg.adjustedForContrast(against: bgColor, minContrast: 4.5)
        var pH: CGFloat = 0, pS: CGFloat = 0, pL: CGFloat = 0
        primaryText.toHSL(&pH, &pS, &pL)
        let secondaryShift: CGFloat = bgColor.isLightColor ? 0.14 : -0.14
        let rawSecondary = UIColor.fromHSL(h: pH, s: pS * 0.85, l: max(0.08, min(0.92, pL + secondaryShift)))
        let secondaryText = rawSecondary.adjustedForContrast(against: bgColor, minContrast: 4.5)

        let actionBar = dominantColor(in: pixels, width: w, height: h, xRange: rightMinX..<w, avoidHue: bgH)
            ?? UIColor.blend(bgColor, with: primaryText, ratio: 0.35)

        let result = ArtworkPalette(
            backgroundColor: bgColor,
            primaryTextColor: primaryText,
            secondaryTextColor: secondaryText,
            actionBarColor: actionBar
        )
        if let key = cacheKey as NSString? {
            paletteCache.setObject(PaletteBox(result), forKey: key)
        }
        return result
    }

    func artwork(for song: Song, targetSize: CGSize = CGSize(width: 512, height: 512)) -> UIImage? {
        let key = "\(song.id)-\(Int(targetSize.width))" as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        var loaded: UIImage?
        switch song.source {
        case .iTunes:
            if let pid = song.persistentMediaID {
                let predicate = MPMediaPropertyPredicate(value: pid, forProperty: MPMediaItemPropertyPersistentID)
                let query = MPMediaQuery(filterPredicates: [predicate])
                loaded = query.items?.first?.artwork?.image(at: targetSize)
            }
        case .sandbox:
            if let url = song.fileURL {
                loaded = loadSandboxArtwork(for: url)
            }
        }
        if let img = loaded {
            imageCache.setObject(img, forKey: key)
        }
        return loaded
    }

    func invalidateCache(for songId: String) {
        imageCache.removeAllObjects()
        paletteCache.removeObject(forKey: songId as NSString)
    }

    private func loadSandboxArtwork(for url: URL) -> UIImage? {
        let asset = AVURLAsset(url: url)
        for item in asset.commonMetadata where item.commonKey == .commonKeyArtwork {
            if let data = item.dataValue, let image = UIImage(data: data) {
                return image
            }
        }
        for format in asset.availableMetadataFormats {
            for item in asset.metadata(forFormat: format) {
                if item.commonKey == .commonKeyArtwork, let data = item.dataValue, let image = UIImage(data: data) {
                    return image
                }
            }
        }
        // Fallback: sidecar cover.jpg / folder.jpg / album.jpg in same folder
        let folder = url.deletingLastPathComponent()
        let candidates = ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "front.jpg", "album.jpg"]
        for name in candidates {
            let candidateURL = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: candidateURL.path),
               let img = UIImage(contentsOfFile: candidateURL.path) {
                return img
            }
        }
        return nil
    }

    private func scaledSize(width: Int, height: Int, maxArea: Int) -> (width: Int, height: Int) {
        let area = max(1, width * height)
        if area <= maxArea {
            return (max(1, width), max(1, height))
        }
        let scale = sqrt(Double(maxArea) / Double(area))
        return (max(1, Int(Double(width) * scale)), max(1, Int(Double(height) * scale)))
    }

    private func rgbaPixels(from cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }

    private func dominantColor(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        xRange: Range<Int>,
        avoidHue: CGFloat?,
        allowGrayscale: Bool = false
    ) -> UIColor? {
        var buckets: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        let strideStep = max(1, (width * height) / 4000)

        for y in stride(from: 0, to: height, by: max(1, strideStep)) {
            for x in xRange {
                let offset = (y * width + x) * 4
                let a = pixels[offset + 3]
                if a < 128 { continue }
                let r = Int(pixels[offset])
                let g = Int(pixels[offset + 1])
                let b = Int(pixels[offset + 2])

                let maxC = max(r, max(g, b))
                let minC = min(r, min(g, b))
                if !allowGrayscale {
                    // Filter near-white, near-black, and muddy low-saturation tones
                    if maxC < 22 || minC > 235 { continue }
                    if maxC - minC < 16 { continue }
                }

                let key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
                var cur = buckets[key] ?? (0, 0, 0, 0)
                cur.count += 1
                cur.r += r
                cur.g += g
                cur.b += b
                buckets[key] = cur
            }
        }

        let sorted = buckets.values.sorted { $0.count > $1.count }
        for entry in sorted {
            let color = UIColor(
                red: CGFloat(entry.r) / CGFloat(entry.count * 255),
                green: CGFloat(entry.g) / CGFloat(entry.count * 255),
                blue: CGFloat(entry.b) / CGFloat(entry.count * 255),
                alpha: 1.0
            )
            if let avoid = avoidHue {
                var h: CGFloat = 0, s: CGFloat = 0, l: CGFloat = 0
                color.toHSL(&h, &s, &l)
                let rawDiff = abs(h - avoid)
                let hueDeg = min(rawDiff, 1.0 - rawDiff) * 360.0
                if hueDeg < 10.0 { continue }
            }
            return color
        }
        return nil
    }
}
