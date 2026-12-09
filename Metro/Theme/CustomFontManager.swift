import Foundation
import SwiftUI
import CoreText
import UIKit

final class CustomFontManager: ObservableObject {
    static let shared = CustomFontManager()
    static let maxFontBytes: Int = 20 * 1024 * 1024 // 20 MB matching Android

    @Published private(set) var customPostScriptName: String?
    @Published private(set) var customFontDisplayName: String = ""

    private var storageURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        return appSupport.appendingPathComponent("custom-font")
    }

    private init() {
        if PreferencesStore.shared.isCustomFont,
           FileManager.default.fileExists(atPath: storageURL.path) {
            if let psName = registerFontFile(at: storageURL) {
                self.customPostScriptName = psName
                self.customFontDisplayName = PreferencesStore.shared.customFontName
            }
        }
    }

    @discardableResult
    func importFont(from sourceURL: URL) throws -> String {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: sourceURL)
        guard data.count <= Self.maxFontBytes else {
            throw NSError(domain: "MetroFont", code: 1, userInfo: [NSLocalizedDescriptionKey: "Font file exceeds 20 MB limit"])
        }

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: tempURL, options: .atomic)
        guard let psName = registerFontFile(at: tempURL) else {
            try? FileManager.default.removeItem(at: tempURL)
            throw NSError(domain: "MetroFont", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid TTF/OTF font file"])
        }

        if FileManager.default.fileExists(atPath: storageURL.path) {
            try? FileManager.default.removeItem(at: storageURL)
        }
        try data.write(to: storageURL, options: .atomic)
        _ = registerFontFile(at: storageURL)
        try? FileManager.default.removeItem(at: tempURL)

        let displayName = sourceURL.lastPathComponent
        DispatchQueue.main.async {
            self.customPostScriptName = psName
            self.customFontDisplayName = displayName
            PreferencesStore.shared.isCustomFont = true
            PreferencesStore.shared.customFontName = displayName
        }
        return displayName
    }

    func reset() {
        try? FileManager.default.removeItem(at: storageURL)
        customPostScriptName = nil
        customFontDisplayName = ""
        PreferencesStore.shared.isCustomFont = false
        PreferencesStore.shared.customFontName = ""
    }

    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if let psName = customPostScriptName {
            return .custom(psName, size: size)
        }
        let manropeName: String
        switch weight {
        case .ultraLight, .thin: manropeName = "Manrope-ExtraLight"
        case .light: manropeName = "Manrope-Light"
        case .medium: manropeName = "Manrope-Medium"
        case .semibold: manropeName = "Manrope-SemiBold"
        case .bold: manropeName = "Manrope-Bold"
        case .heavy, .black: manropeName = "Manrope-ExtraBold"
        default: manropeName = "Manrope-Regular"
        }
        if UIFont(name: manropeName, size: size) != nil {
            return .custom(manropeName, size: size)
        }
        return .system(size: size, weight: weight)
    }

    private func registerFontFile(at url: URL) -> String? {
        guard let provider = CGDataProvider(url: url as CFURL),
              let cgFont = CGFont(provider),
              let psName = cgFont.postScriptName as String? else {
            return nil
        }
        var error: Unmanaged<CFError>?
        let ok = CTFontManagerRegisterGraphicsFont(cgFont, &error)
        if !ok {
            // If already registered, still valid
            if UIFont(name: psName, size: 14) != nil {
                return psName
            }
            return nil
        }
        return psName
    }
}
