import Foundation
import UIKit

struct Song: Identifiable, Hashable, Codable {
    let id: String
    let source: MusicSource
    let persistentMediaID: UInt64?
    var title: String
    var trackNumber: Int
    var discNumber: Int
    var year: Int
    var durationMs: Int64
    /// Relative path under Documents for `.sandbox`, or `ipod-library://...` URL string for `.iTunes`.
    var dataPath: String
    var dateAdded: TimeInterval
    var dateModified: TimeInterval
    var albumId: String
    var albumName: String
    var artistId: String
    var artistName: String
    var composer: String
    var albumArtist: String
    var genreName: String
    var fileFormat: String
    var bitrateKbps: Int
    var sampleRateHz: Int
    var fileSizeBytes: Int64

    var durationSeconds: TimeInterval {
        TimeInterval(durationMs) / 1000.0
    }

    var isReadOnly: Bool {
        source == .iTunes
    }

    var fileURL: URL? {
        switch source {
        case .iTunes:
            return URL(string: dataPath)
        case .sandbox:
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            if dataPath.hasPrefix("/") {
                return URL(fileURLWithPath: dataPath)
            }
            return docs?.appendingPathComponent(dataPath)
        }
    }

    var extraInfoText: String {
        var parts: [String] = []
        if !fileFormat.isEmpty { parts.append(fileFormat.uppercased()) }
        if bitrateKbps > 0 { parts.append("\(bitrateKbps) kb/s") }
        if sampleRateHz > 0 {
            let khz = Double(sampleRateHz) / 1000.0
            parts.append(String(format: "%.1f kHz", khz))
        }
        return parts.joined(separator: " • ")
    }

    static let empty = Song(
        id: "-1",
        source: .sandbox,
        persistentMediaID: nil,
        title: "",
        trackNumber: 0,
        discNumber: 0,
        year: 0,
        durationMs: 0,
        dataPath: "",
        dateAdded: 0,
        dateModified: 0,
        albumId: "",
        albumName: "",
        artistId: "",
        artistName: "",
        composer: "",
        albumArtist: "",
        genreName: "",
        fileFormat: "",
        bitrateKbps: 0,
        sampleRateHz: 0,
        fileSizeBytes: 0
    )
}

struct Album: Identifiable, Hashable {
    let id: String
    let songs: [Song]

    var title: String { songs.first?.albumName ?? "Unknown Album" }
    var artistId: String { songs.first?.artistId ?? "" }
    var artistName: String { songs.first?.artistName ?? "Unknown Artist" }
    var albumArtist: String {
        let aa = songs.first?.albumArtist ?? ""
        return aa.isEmpty ? artistName : aa
    }
    var year: Int { songs.map(\.year).max() ?? 0 }
    var dateModified: TimeInterval { songs.map(\.dateModified).max() ?? 0 }
    var songCount: Int { songs.count }
    var totalDurationMs: Int64 { songs.reduce(0) { $0 + $1.durationMs } }
    var representativeSong: Song? { songs.first }
}

struct Artist: Identifiable, Hashable {
    let id: String
    let name: String
    let albums: [Album]
    let isAlbumArtist: Bool

    var songs: [Song] { albums.flatMap(\.songs) }
    var songCount: Int { songs.count }
    var albumCount: Int { albums.count }
    var totalDurationMs: Int64 { songs.reduce(0) { $0 + $1.durationMs } }
    var representativeSong: Song? { songs.first }
}

struct Genre: Identifiable, Hashable {
    let id: String
    let name: String
    let songs: [Song]

    var songCount: Int { songs.count }
    var representativeSong: Song? { songs.first }
}

struct MetroPlaylist: Identifiable, Hashable, Codable {
    let id: Int64
    var name: String
    var songIds: [String]
}

struct PlaybackBookmark: Identifiable, Codable, Hashable {
    let songPath: String
    let positionMs: Int64
    let createdAt: TimeInterval

    var id: String { "\(songPath)#\(positionMs)" }
}

struct HiddenSongRecord: Identifiable, Codable, Hashable {
    let songId: String
    let title: String
    let artist: String

    var id: String { songId }
}

struct HomeSection: Identifiable {
    enum Kind: Int {
        case topArtists = 0
        case topAlbums = 1
        case recentArtists = 2
        case recentAlbums = 3
        case favorites = 4
    }

    let kind: Kind
    let titleKey: String
    let artists: [Artist]
    let albums: [Album]
    let songs: [Song]

    var id: Int { kind.rawValue }
}

enum TimeFormatter {
    static func formatMs(_ ms: Int64) -> String {
        let totalSeconds = max(0, Int(ms / 1000))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func formatSeconds(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        return formatMs(Int64(seconds * 1000.0))
    }

    static func formatTotalDuration(_ ms: Int64) -> String {
        let totalSeconds = max(0, Int(ms / 1000))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m \(totalSeconds % 60)s"
    }
}
