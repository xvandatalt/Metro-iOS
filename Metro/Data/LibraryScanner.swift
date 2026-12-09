import Foundation
import MediaPlayer
import AVFoundation

/// Dual-source iOS 15 Library Scanner:
/// 1. iTunes synced local music (`MPMediaQuery.songs()` strictly excluding cloud & DRM Apple Music items).
/// 2. App Sandbox `Documents/` folder (accessible via Files app & Finder/iTunes File Sharing).
final class LibraryScanner {
    static let shared = LibraryScanner()

    static let supportedAudioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "wav", "aiff", "aif", "alac", "caf", "mp4", "m4b", "opus", "ogg"
    ]

    static let internalExcludedFolders: Set<String> = ["Backups", "Lyrics"]

    private init() {}

    var documentsDirectoryURL: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: - iTunes Authorization

    var iTunesAuthorizationStatus: MPMediaLibraryAuthorizationStatus {
        MPMediaLibrary.authorizationStatus()
    }

    func requestITunesAuthorization(completion: @escaping (MPMediaLibraryAuthorizationStatus) -> Void) {
        MPMediaLibrary.requestAuthorization { status in
            DispatchQueue.main.async {
                completion(status)
            }
        }
    }

    // MARK: - Scan Both Sources

    func scanAll(
        includeITunes: Bool,
        includeDocuments: Bool,
        blacklistPaths: [String],
        minDurationSec: Int
    ) -> [Song] {
        var combined: [Song] = []
        if includeITunes && iTunesAuthorizationStatus == .authorized {
            combined.append(contentsOf: scanITunesLibrary(minDurationSec: minDurationSec))
        }
        if includeDocuments {
            combined.append(contentsOf: scanDocumentsSandbox(blacklistPaths: blacklistPaths, minDurationSec: minDurationSec))
        }
        return combined
    }

    /// Scans local synced iTunes music ONLY — filters out Apple Music Cloud & DRM-protected items.
    func scanITunesLibrary(minDurationSec: Int) -> [Song] {
        guard iTunesAuthorizationStatus == .authorized else { return [] }
        let query = MPMediaQuery.songs()
        guard let items = query.items else { return [] }

        var songs: [Song] = []
        songs.reserveCapacity(items.count)

        for item in items {
            // Strict non-DRM, non-cloud check
            if item.isCloudItem { continue }
            if item.hasProtectedAsset { continue }
            guard let assetURL = item.assetURL else { continue }

            let durationMs = Int64(item.playbackDuration * 1000.0)
            if durationMs < Int64(minDurationSec) * 1000 { continue }

            let title = (item.title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "Unknown Title"
            let artistName = (item.artist?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "Unknown Artist"
            let albumName = (item.albumTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "Unknown Album"
            let albumArtist = item.albumArtist?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let genreName = item.genre?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let composer = item.composer?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let year: Int
            if let releaseDate = item.releaseDate {
                year = Calendar.current.component(.year, from: releaseDate)
            } else {
                year = 0
            }

            let song = Song(
                id: "itunes:\(item.persistentID)",
                source: .iTunes,
                persistentMediaID: item.persistentID,
                title: title,
                trackNumber: item.albumTrackNumber,
                discNumber: item.discNumber,
                year: year,
                durationMs: durationMs,
                dataPath: assetURL.absoluteString,
                dateAdded: item.dateAdded.timeIntervalSince1970,
                dateModified: item.dateAdded.timeIntervalSince1970,
                albumId: "itunes-alb:\(item.albumPersistentID)",
                albumName: albumName,
                artistId: "itunes-art:\(item.artistPersistentID)",
                artistName: artistName,
                composer: composer,
                albumArtist: albumArtist,
                genreName: genreName,
                fileFormat: assetURL.pathExtension.isEmpty ? "M4A" : assetURL.pathExtension.uppercased(),
                bitrateKbps: 0,
                sampleRateHz: 44100,
                fileSizeBytes: 0
            )
            songs.append(song)
        }
        return songs
    }

    /// Recursively scans app sandbox `Documents/` directory.
    func scanDocumentsSandbox(blacklistPaths: [String], minDurationSec: Int) -> [Song] {
        let rootURL = documentsDirectoryURL
        let fm = FileManager.default
        let normalizedBlacklist = blacklistPaths.map { $0.lowercased() }

        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .contentModificationDateKey, .creationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var songs: [Song] = []
        let rootPath = rootURL.standardizedFileURL.path

        for case let fileURL as URL in enumerator {
            let stdURL = fileURL.standardizedFileURL
            let relPath = relativePath(of: stdURL.path, rootPath: rootPath)

            // Skip internal folders at root
            let firstComponent = relPath.split(separator: "/").first.map(String.init) ?? ""
            if Self.internalExcludedFolders.contains(firstComponent) {
                enumerator.skipDescendants()
                continue
            }

            // Skip blacklisted folders
            let lowerRel = relPath.lowercased()
            if normalizedBlacklist.contains(where: { lowerRel == $0 || lowerRel.hasPrefix($0 + "/") }) {
                enumerator.skipDescendants()
                continue
            }

            guard let values = try? stdURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .creationDateKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }

            let ext = stdURL.pathExtension.lowercased()
            guard Self.supportedAudioExtensions.contains(ext) else { continue }

            if let song = parseSandboxAudioFile(url: stdURL, relativePath: relPath, resourceValues: values, minDurationSec: minDurationSec) {
                songs.append(song)
            }
        }
        return songs
    }

    func importFilesToDocuments(_ sourceURLs: [URL]) -> Int {
        let fm = FileManager.default
        let destRoot = documentsDirectoryURL
        var imported = 0

        for src in sourceURLs {
            let accessed = src.startAccessingSecurityScopedResource()
            defer { if accessed { src.stopAccessingSecurityScopedResource() } }

            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: src.path, isDirectory: &isDir) else { continue }

            if isDir.boolValue {
                let targetDir = destRoot.appendingPathComponent(src.lastPathComponent, isDirectory: true)
                try? fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
                if let subEnum = fm.enumerator(at: src, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                    for case let subURL as URL in subEnum {
                        guard Self.supportedAudioExtensions.contains(subURL.pathExtension.lowercased()) || subURL.pathExtension.lowercased() == "lrc" else { continue }
                        let rel = relativePath(of: subURL.standardizedFileURL.path, rootPath: src.standardizedFileURL.path)
                        let dest = targetDir.appendingPathComponent(rel)
                        try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                        if !fm.fileExists(atPath: dest.path) {
                            if (try? fm.copyItem(at: subURL, to: dest)) != nil {
                                imported += 1
                            }
                        }
                    }
                }
            } else {
                let ext = src.pathExtension.lowercased()
                guard Self.supportedAudioExtensions.contains(ext) || ext == "lrc" else { continue }
                let dest = uniqueDestinationURL(for: src.lastPathComponent, in: destRoot)
                if (try? fm.copyItem(at: src, to: dest)) != nil {
                    imported += 1
                }
            }
        }
        return imported
    }

    private func parseSandboxAudioFile(
        url: URL,
        relativePath: String,
        resourceValues: URLResourceValues,
        minDurationSec: Int
    ) -> Song? {
        let asset = AVURLAsset(url: url)
        let durationSec = CMTimeGetSeconds(asset.duration)
        guard durationSec.isFinite && durationSec > 0 else { return nil }
        let durationMs = Int64(durationSec * 1000.0)
        if durationMs < Int64(minDurationSec) * 1000 { return nil }

        var title = url.deletingPathExtension().lastPathComponent
        var artistName = "Unknown Artist"
        var albumName = url.deletingLastPathComponent().lastPathComponent
        if albumName.isEmpty || albumName == "Documents" {
            albumName = "Unknown Album"
        }
        var albumArtist = ""
        var genreName = ""
        var composer = ""
        var year = 0
        var trackNumber = 0
        var discNumber = 0

        for item in asset.commonMetadata {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle:
                if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { title = v }
            case .commonKeyArtist:
                if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { artistName = v }
            case .commonKeyAlbumName:
                if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { albumName = v }
            case .commonKeyType:
                if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { genreName = v }
            case .commonKeyCreator:
                if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { composer = v }
            case .commonKeyCreationDate:
                if let v = item.stringValue, let y = Int(v.prefix(4)) { year = y }
            default:
                break
            }
        }

        // Format-specific tags (track number, disc number, album artist, genre, year)
        for format in asset.availableMetadataFormats {
            for item in asset.metadata(forFormat: format) {
                let idStr = (item.identifier?.rawValue ?? "").lowercased()
                let keyStr = (item.key as? String ?? "").lowercased()

                if idStr.contains("albumartist") || keyStr == "tpe2" || keyStr == "aart" {
                    if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
                        albumArtist = v
                    }
                } else if idStr.contains("tracknumber") || keyStr == "trck" || keyStr == "trkn" {
                    if let v = item.stringValue {
                        let first = v.split(separator: "/").first.map(String.init) ?? v
                        if let n = Int(first.trimmingCharacters(in: .whitespaces)) { trackNumber = n }
                    } else if let n = item.numberValue?.intValue {
                        trackNumber = n
                    }
                } else if idStr.contains("discnumber") || keyStr == "tpos" || keyStr == "disk" {
                    if let v = item.stringValue {
                        let first = v.split(separator: "/").first.map(String.init) ?? v
                        if let n = Int(first.trimmingCharacters(in: .whitespaces)) { discNumber = n }
                    } else if let n = item.numberValue?.intValue {
                        discNumber = n
                    }
                } else if genreName.isEmpty && (idStr.contains("genre") || keyStr == "tcon" || keyStr == "©gen") {
                    if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
                        genreName = v
                    }
                } else if year == 0 && (keyStr == "tyer" || keyStr == "tdrc" || keyStr == "©day") {
                    if let v = item.stringValue, let y = Int(v.prefix(4)) { year = y }
                } else if composer.isEmpty && (keyStr == "tcom" || keyStr == "©wrt") {
                    if let v = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
                        composer = v
                    }
                }
            }
        }

        var bitrateKbps = 0
        var sampleRateHz = 44100
        if let track = asset.tracks(withMediaType: .audio).first {
            bitrateKbps = Int(track.estimatedDataRate / 1000.0)
            if let desc = track.formatDescriptions.first {
                let audioDesc = desc as! CMAudioFormatDescription
                if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(audioDesc)?.pointee {
                    sampleRateHz = Int(asbd.mSampleRate)
                }
            }
        }

        let fileSize = Int64(resourceValues.fileSize ?? 0)
        if bitrateKbps == 0 && fileSize > 0 && durationSec > 0 {
            bitrateKbps = Int((Double(fileSize) * 8.0) / (durationSec * 1000.0))
        }

        let albumKey = "\(albumName.lowercased())::\((albumArtist.isEmpty ? artistName : albumArtist).lowercased())"
        let artistKey = artistName.lowercased()
        let dateModified = resourceValues.contentModificationDate?.timeIntervalSince1970 ?? Date().timeIntervalSince1970
        let dateAdded = resourceValues.creationDate?.timeIntervalSince1970 ?? dateModified

        return Song(
            id: "doc:\(relativePath)",
            source: .sandbox,
            persistentMediaID: nil,
            title: title,
            trackNumber: trackNumber,
            discNumber: discNumber,
            year: year,
            durationMs: durationMs,
            dataPath: relativePath,
            dateAdded: dateAdded,
            dateModified: dateModified,
            albumId: "doc-alb:\(albumKey)",
            albumName: albumName,
            artistId: "doc-art:\(artistKey)",
            artistName: artistName,
            composer: composer,
            albumArtist: albumArtist,
            genreName: genreName,
            fileFormat: url.pathExtension.uppercased(),
            bitrateKbps: bitrateKbps,
            sampleRateHz: sampleRateHz,
            fileSizeBytes: fileSize
        )
    }

    private func relativePath(of path: String, rootPath: String) -> String {
        if path.hasPrefix(rootPath) {
            var rel = String(path.dropFirst(rootPath.count))
            if rel.hasPrefix("/") { rel.removeFirst() }
            return rel
        }
        return path
    }

    private func uniqueDestinationURL(for filename: String, in directory: URL) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(filename)
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        let base = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        for idx in 2...999 {
            let name = ext.isEmpty ? "\(base) (\(idx))" : "\(base) (\(idx)).\(ext)"
            candidate = directory.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return directory.appendingPathComponent("\(UUID().uuidString).\(ext)")
    }
}
