import Foundation
import Combine

final class LocalizationManager: ObservableObject {
    static let shared = LocalizationManager()

    @Published var languageCode: String {
        didSet {
            UserDefaults.standard.set(languageCode, forKey: "language_name")
            reloadBundle()
        }
    }

    private(set) var activeBundle: Bundle = .main

    private init() {
        let saved = UserDefaults.standard.string(forKey: "language_name") ?? "auto"
        self.languageCode = saved
        reloadBundle()
    }

    var resolvedLocaleCode: String {
        if languageCode == "en" || languageCode == "vi" {
            return languageCode
        }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        return preferred.hasPrefix("vi") ? "vi" : "en"
    }

    private func reloadBundle() {
        let code = resolvedLocaleCode
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            activeBundle = bundle
        } else if let path = Bundle.main.path(forResource: "en", ofType: "lproj"),
                  let bundle = Bundle(path: path) {
            activeBundle = bundle
        } else {
            activeBundle = .main
        }
    }

    func string(_ key: String, fallback: String? = nil) -> String {
        let value = activeBundle.localizedString(forKey: key, value: "__MISSING__", table: nil)
        if value != "__MISSING__" {
            return value
        }
        if let enPath = Bundle.main.path(forResource: "en", ofType: "lproj"),
           let enBundle = Bundle(path: enPath) {
            let enVal = enBundle.localizedString(forKey: key, value: "__MISSING__", table: nil)
            if enVal != "__MISSING__" { return enVal }
        }
        return fallback ?? key
    }

    func format(_ key: String, _ args: CVarArg...) -> String {
        let template = string(key)
        return String(format: template, locale: Locale(identifier: resolvedLocaleCode), arguments: args)
    }
}

func L(_ key: String, fallback: String? = nil) -> String {
    LocalizationManager.shared.string(key, fallback: fallback)
}

func LFormat(_ key: String, _ args: CVarArg...) -> String {
    let template = LocalizationManager.shared.string(key)
    return String(format: template, locale: Locale(identifier: LocalizationManager.shared.resolvedLocaleCode), arguments: args)
}
