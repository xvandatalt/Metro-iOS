import SwiftUI
import UIKit

struct MetroColorPalette {
    static let defaultAccentHex: UInt32 = 0x7C4DFF // md_deep_purple_A200

    static let lightSurfaceHex: UInt32 = 0xFFFFFF
    static let darkSurfaceHex: UInt32 = 0x202124
    static let blackSurfaceHex: UInt32 = 0x000000
    static let darkerSurfaceHex: UInt32 = 0x353535
    static let lighterSurfaceHex: UInt32 = 0xDDDDDD
    static let bottomSheetDarkHex: UInt32 = 0x202020

    static let accentColors: [UInt32] = [
        0xFF1744, 0xF50057, 0xD500F9, 0x651FFF,
        0x3D5AFE, 0x2979FF, 0x00B0FF, 0x00E5FF,
        0x1DE9B6, 0x00E676, 0x76FF03, 0xC6FF00,
        0xFFEA00, 0xFFC400, 0xFF9100, 0xFF3D00
    ]

    static let accentSubShades: [[UInt32]] = [
        [0xFF8A80, 0xFF5252, 0xFF1744, 0xD50000],
        [0xFF80AB, 0xFF4081, 0xF50057, 0xC51162],
        [0xEA80FC, 0xE040FB, 0xD500F9, 0xAA00FF],
        [0xB388FF, 0x7C4DFF, 0x651FFF, 0x6200EA],
        [0x8C9EFF, 0x536DFE, 0x3D5AFE, 0x304FFE],
        [0x82B1FF, 0x448AFF, 0x2979FF, 0x2962FF],
        [0x80D8FF, 0x40C4FF, 0x00B0FF, 0x0091EA],
        [0x84FFFF, 0x18FFFF, 0x00E5FF, 0x00B8D4],
        [0xA7FFEB, 0x64FFDA, 0x1DE9B6, 0x00BFA5],
        [0xB9F6CA, 0x69F0AE, 0x00E676, 0x00C853],
        [0xCCFF90, 0xB2FF59, 0x76FF03, 0x64DD17],
        [0xF4FF81, 0xEEFF41, 0xC6FF00, 0xAEEA00],
        [0xFFFF8D, 0xFFFF00, 0xFFEA00, 0xFFD600],
        [0xFFE57F, 0xFFD740, 0xFFC400, 0xFFAB00],
        [0xFFD180, 0xFFAB40, 0xFF9100, 0xFF6D00],
        [0xFF9E80, 0xFF6E40, 0xFF3D00, 0xDD2C00]
    ]
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }

    var hexUInt32: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        let ri = UInt32(max(0, min(255, Int(round(r * 255)))))
        let gi = UInt32(max(0, min(255, Int(round(g * 255)))))
        let bi = UInt32(max(0, min(255, Int(round(b * 255)))))
        return (ri << 16) | (gi << 8) | bi
    }

    /// Exact port of Android ColorUtils.blendARGB(color1, color2, ratio).
    static func blend(_ c1: UIColor, with c2: UIColor, ratio: CGFloat) -> UIColor {
        let t = max(0, min(1, ratio))
        let inv = 1.0 - t
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        c1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        c2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 * inv + r2 * t,
            green: g1 * inv + g2 * t,
            blue: b1 * inv + b2 * t,
            alpha: a1 * inv + a2 * t
        )
    }

    /// Exact port of ColorUtil.desaturateColor(color, 0.4f): S' = S * 0.4 + 0.12
    func metroDesaturated(ratio: CGFloat = 0.4) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        if s <= 0.001 { return self }
        let newS = max(0, min(1, s * ratio + 0.2 * (1.0 - ratio)))
        return UIColor(hue: h, saturation: newS, brightness: b, alpha: a)
    }

    func darkened(by amount: CGFloat = 0.2) -> UIColor {
        UIColor.blend(self, with: .black, ratio: amount)
    }

    var relativeLuminance: CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func linearize(_ c: CGFloat) -> CGFloat {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    var isLightColor: Bool {
        relativeLuminance > 0.42
    }

    static func contrastRatio(_ c1: UIColor, _ c2: UIColor) -> CGFloat {
        let l1 = max(c1.relativeLuminance, c2.relativeLuminance)
        let l2 = min(c1.relativeLuminance, c2.relativeLuminance)
        return (l1 + 0.05) / (l2 + 0.05)
    }

    func contrastingForeground() -> UIColor {
        isLightColor ? UIColor(white: 0.08, alpha: 1.0) : .white
    }

    /// Adjust lightness (HSL) until WCAG contrast >= minContrast against background.
    func adjustedForContrast(against bg: UIColor, minContrast: CGFloat = 4.5) -> UIColor {
        if UIColor.contrastRatio(self, bg) >= minContrast { return self }
        var h: CGFloat = 0, s: CGFloat = 0, l: CGFloat = 0
        toHSL(&h, &s, &l)
        let bgLight = bg.isLightColor
        let step: CGFloat = bgLight ? -0.05 : 0.05
        var candidate = self
        for _ in 0..<22 {
            l = max(0, min(1, l + step))
            candidate = UIColor.fromHSL(h: h, s: s, l: l)
            if UIColor.contrastRatio(candidate, bg) >= minContrast {
                return candidate
            }
        }
        return bgLight ? UIColor(hex: 0x1A1A1A) : .white
    }

    func toHSL(_ h: inout CGFloat, _ s: inout CGFloat, _ l: inout CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        l = (maxC + minC) / 2.0
        if delta < 0.0001 {
            h = 0
            s = 0
        } else {
            s = l > 0.5 ? delta / (2.0 - maxC - minC) : delta / (maxC + minC)
            if maxC == r {
                h = ((g - b) / delta + (g < b ? 6 : 0)) / 6.0
            } else if maxC == g {
                h = ((b - r) / delta + 2) / 6.0
            } else {
                h = ((r - g) / delta + 4) / 6.0
            }
        }
    }

    static func fromHSL(h: CGFloat, s: CGFloat, l: CGFloat, alpha: CGFloat = 1.0) -> UIColor {
        let hue = (h.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)
        let sat = max(0, min(1, s))
        let light = max(0, min(1, l))
        if sat <= 0.0001 {
            return UIColor(red: light, green: light, blue: light, alpha: alpha)
        }
        let q = light < 0.5 ? light * (1 + sat) : light + sat - light * sat
        let p = 2 * light - q
        func hue2rgb(_ tIn: CGFloat) -> CGFloat {
            var t = tIn
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6 * t }
            if t < 1.0 / 2.0 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6 }
            return p
        }
        return UIColor(
            red: hue2rgb(hue + 1.0 / 3.0),
            green: hue2rgb(hue),
            blue: hue2rgb(hue - 1.0 / 3.0),
            alpha: alpha
        )
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(UIColor(hex: hex, alpha: CGFloat(alpha)))
    }
}
