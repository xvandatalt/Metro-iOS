import SwiftUI
import UIKit

struct MetroThemeColors {
    let isDark: Bool
    let isBlack: Bool
    let surfaceUIColor: UIColor
    let accentUIColor: UIColor

    var surface: Color { Color(surfaceUIColor) }
    var accent: Color { Color(accentUIColor) }
    var onAccent: Color { Color(accentUIColor.contrastingForeground()) }

    /// Exact port of `darkAccentColor()` for bottom nav & sliding panel surface tinting
    var slidingPanelSurface: Color {
        let ratio: CGFloat = isDark ? 0.92 : 0.90
        return Color(UIColor.blend(accentUIColor, with: surfaceUIColor, ratio: ratio))
    }

    /// Exact port of `darkAccentColorVariant()` for elevated action buttons
    var elevatedAccentSurface: Color {
        let ratio: CGFloat = isDark ? 0.94 : 0.90
        return Color(UIColor.blend(accentUIColor, with: surfaceUIColor, ratio: ratio))
    }

    var cardSurface: Color {
        if isBlack { return Color(hex: 0x121212) }
        if isDark { return Color(hex: 0x2B2C30) }
        return Color(hex: 0xF5F5F7)
    }

    var bottomSheetSurface: Color {
        if isBlack { return .black }
        if isDark { return Color(hex: MetroColorPalette.bottomSheetDarkHex) }
        return .white
    }

    var textPrimary: Color {
        isDark ? Color.white : Color.black.opacity(0.87)
    }

    var textSecondary: Color {
        isDark ? Color.white.opacity(0.70) : Color.black.opacity(0.54)
    }

    var textDisabled: Color {
        isDark ? Color.white.opacity(0.30) : Color.black.opacity(0.38)
    }

    var divider: Color {
        isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.12)
    }

    var activeIndicatorPill: Color {
        Color(accentUIColor.withAlphaComponent(0.14))
    }

    var badgeCircleFill: Color {
        Color(accentUIColor.withAlphaComponent(0.22))
    }

    var preferredColorScheme: ColorScheme? {
        switch PreferencesStore.shared.generalTheme {
        case .light: return .light
        case .dark, .black: return .dark
        case .auto: return nil
        }
    }

    static func resolve(
        prefs: PreferencesStore,
        systemColorScheme: ColorScheme,
        dynamicArtworkPalette: ArtworkPalette? = nil
    ) -> MetroThemeColors {
        let effectiveDark: Bool
        switch prefs.generalTheme {
        case .light: effectiveDark = false
        case .dark, .black: effectiveDark = true
        case .auto: effectiveDark = (systemColorScheme == .dark)
        }
        let effectiveBlack = effectiveDark && (prefs.isBlackTheme || prefs.generalTheme == .black)

        let baseSurface: UIColor
        if effectiveBlack {
            baseSurface = UIColor(hex: MetroColorPalette.blackSurfaceHex)
        } else if effectiveDark {
            baseSurface = UIColor(hex: MetroColorPalette.darkSurfaceHex)
        } else {
            baseSurface = UIColor(hex: MetroColorPalette.lightSurfaceHex)
        }

        var accent = UIColor(hex: prefs.accentColorHex)
        if prefs.isMaterialYou, let palette = dynamicArtworkPalette, palette != .fallback {
            accent = palette.actionBarColor.adjustedForContrast(against: baseSurface, minContrast: 3.0)
        } else if !prefs.isMaterialYou && effectiveDark && prefs.isDesaturatedColor {
            accent = accent.metroDesaturated(ratio: 0.4)
        }

        return MetroThemeColors(
            isDark: effectiveDark,
            isBlack: effectiveBlack,
            surfaceUIColor: baseSurface,
            accentUIColor: accent
        )
    }
}
