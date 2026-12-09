import Foundation

/// Exact port of Metro Android's `RealSearchRepository.kt` Vietnamese accent-insensitive search:
/// - Normalizes via NFD, maps đ/Đ -> d, strips combining diacritical marks (\p{Mn}), lowercases.
/// - When the user types without accents (e.g. "den vau", "duong"), matches accent-insensitively.
/// - When the user types with accents (e.g. "đường"), preserves diacritics for precise matching.
enum VietnameseSearchEngine {
    static func normalizedForSearch(_ text: String) -> String {
        let replaced = text
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
        let decomposed = replaced.decomposedStringWithCanonicalMapping
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(decomposed.unicodeScalars.count)
        for scalar in decomposed.unicodeScalars {
            if scalar.properties.generalCategory != .nonspacingMark {
                scalars.append(scalar)
            }
        }
        return String(scalars).lowercased()
    }

    static func matches(candidate: String, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lowerQuery = trimmed.lowercased()
        let normalizedQuery = normalizedForSearch(trimmed)
        let needsAccentInsensitive = (normalizedQuery == lowerQuery)
        if needsAccentInsensitive {
            return normalizedForSearch(candidate).contains(normalizedQuery)
        } else {
            return candidate.lowercased().contains(lowerQuery)
        }
    }
}
