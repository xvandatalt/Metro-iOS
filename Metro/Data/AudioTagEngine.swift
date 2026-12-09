import Foundation
import AVFoundation
import UIKit

struct EditableAudioTags {
    var title: String
    var album: String
    var artist: String
    var albumArtist: String
    var genre: String
    var year: String
    var trackNumber: String
    var discNumber: String
    var composer: String
    var lyrics: String
    var artworkImage: UIImage?
    var removeArtwork: Bool = false
}

/// Tag Editor Engine for Sandbox `Documents/` audio files:
/// - Writes M4A/MP4 metadata via `AVAssetExportSession` passthrough (lossless, instant!).
/// - Writes ID3v2.3 tags + APIC cover art directly onto MP3 files via pure-Swift ID3v2.3 frame encoder.
enum AudioTagEngine {
    static func saveTags(_ tags: EditableAudioTags, for song: Song, completion: @escaping (Result<Void, Error>) -> Void) {
        guard song.source == .sandbox, let url = song.fileURL else {
            completion(.failure(NSError(domain: "MetroTag", code: 1, userInfo: [NSLocalizedDescriptionKey: L("itunes_readonly_notice")])))
            return
        }

        let ext = url.pathExtension.lowercased()
        if ext == "mp3" {
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try writeID3v23(tags: tags, to: url)
                    ArtworkPaletteExtractor.shared.invalidateCache(for: song.id)
                    DispatchQueue.main.async { completion(.success(())) }
                } catch {
                    DispatchQueue.main.async { completion(.failure(error)) }
                }
            }
        } else if ext == "m4a" || ext == "mp4" || ext == "m4b" {
            writeMP4Metadata(tags: tags, to: url, songId: song.id, completion: completion)
        } else {
            completion(.failure(NSError(domain: "MetroTag", code: 2, userInfo: [NSLocalizedDescriptionKey: "Tag writing supports MP3 and M4A/MP4 files in Documents."])))
        }
    }

    // MARK: - M4A / MP4 Lossless Passthrough Rewrite

    private static func writeMP4Metadata(tags: EditableAudioTags, to url: URL, songId: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let asset = AVURLAsset(url: url)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            completion(.failure(NSError(domain: "MetroTag", code: 3, userInfo: [NSLocalizedDescriptionKey: "Export session unavailable"])))
            return
        }

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        exporter.outputURL = tempURL
        exporter.outputFileType = .m4a

        var items: [AVMetadataItem] = []
        func addText(_ id: AVMetadataIdentifier, _ val: String) {
            let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let m = AVMutableMetadataItem()
            m.identifier = id
            m.value = trimmed as NSString
            items.append(m)
        }

        addText(.commonIdentifierTitle, tags.title)
        addText(.commonIdentifierAlbumName, tags.album)
        addText(.commonIdentifierArtist, tags.artist)
        addText(.iTunesMetadataAlbumArtist, tags.albumArtist)
        addText(.iTunesMetadataUserGenre, tags.genre)
        addText(.iTunesMetadataReleaseDate, tags.year)
        addText(.iTunesMetadataComposer, tags.composer)
        addText(.iTunesMetadataLyrics, tags.lyrics)

        if !tags.removeArtwork, let img = tags.artworkImage, let jpeg = img.jpegData(compressionQuality: 0.92) {
            let m = AVMutableMetadataItem()
            m.identifier = .commonIdentifierArtwork
            m.dataType = kCMMetadataBaseDataType_JPEG as String
            m.value = jpeg as NSData
            items.append(m)
        }

        exporter.metadata = items
        exporter.exportAsynchronously {
            DispatchQueue.main.async {
                if exporter.status == .completed {
                    do {
                        _ = try FileManager.default.replaceItemAt(url, withItemAt: tempURL)
                        ArtworkPaletteExtractor.shared.invalidateCache(for: songId)
                        completion(.success(()))
                    } catch {
                        try? FileManager.default.removeItem(at: tempURL)
                        completion(.failure(error))
                    }
                } else {
                    try? FileManager.default.removeItem(at: tempURL)
                    completion(.failure(exporter.error ?? NSError(domain: "MetroTag", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to save M4A tags"])))
                }
            }
        }
    }

    // MARK: - Pure-Swift ID3v2.3 Writer for MP3

    private static func writeID3v23(tags: EditableAudioTags, to url: URL) throws {
        let originalData = try Data(contentsOf: url)
        var audioOffset = 0
        if originalData.count >= 10,
           originalData[0] == 0x49, originalData[1] == 0x44, originalData[2] == 0x33 { // "ID3"
            let s0 = Int(originalData[6] & 0x7F)
            let s1 = Int(originalData[7] & 0x7F)
            let s2 = Int(originalData[8] & 0x7F)
            let s3 = Int(originalData[9] & 0x7F)
            let tagSize = (s0 << 21) | (s1 << 14) | (s2 << 7) | s3
            audioOffset = min(originalData.count, 10 + tagSize)
        }
        let audioPayload = originalData.subdata(in: audioOffset..<originalData.count)

        var frames = Data()
        func appendTextFrame(_ id: String, _ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let idData = id.data(using: .ascii),
                  let utf16 = trimmed.data(using: .utf16) else { return }
            var body = Data([0x01]) // UTF-16 with BOM
            body.append(utf16)
            appendFrame(idData: idData, body: body, to: &frames)
        }

        appendTextFrame("TIT2", tags.title)
        appendTextFrame("TALB", tags.album)
        appendTextFrame("TPE1", tags.artist)
        appendTextFrame("TPE2", tags.albumArtist)
        appendTextFrame("TCON", tags.genre)
        appendTextFrame("TYER", tags.year)
        appendTextFrame("TRCK", tags.trackNumber)
        appendTextFrame("TPOS", tags.discNumber)
        appendTextFrame("TCOM", tags.composer)

        if !tags.lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let idData = "USLT".data(using: .ascii),
           let lang = "eng".data(using: .ascii),
           let utf16 = tags.lyrics.data(using: .utf16) {
            var body = Data([0x01])
            body.append(lang)
            body.append(Data([0xFF, 0xFE, 0x00, 0x00])) // empty descriptor
            body.append(utf16)
            appendFrame(idData: idData, body: body, to: &frames)
        }

        if !tags.removeArtwork, let img = tags.artworkImage, let jpeg = img.jpegData(compressionQuality: 0.90),
           let idData = "APIC".data(using: .ascii),
           let mime = "image/jpeg".data(using: .ascii) {
            var body = Data([0x00]) // ISO-8859-1
            body.append(mime)
            body.append(0x00)       // null terminator
            body.append(0x03)       // Front cover
            body.append(0x00)       // empty description
            body.append(jpeg)
            appendFrame(idData: idData, body: body, to: &frames)
        }

        var header = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00]) // ID3v2.3.0
        let sz = frames.count
        header.append(UInt8((sz >> 21) & 0x7F))
        header.append(UInt8((sz >> 14) & 0x7F))
        header.append(UInt8((sz >> 7) & 0x7F))
        header.append(UInt8(sz & 0x7F))

        var out = Data()
        out.reserveCapacity(header.count + frames.count + audioPayload.count)
        out.append(header)
        out.append(frames)
        out.append(audioPayload)
        try out.write(to: url, options: .atomic)
    }

    private static func appendFrame(idData: Data, body: Data, to buffer: inout Data) {
        buffer.append(idData)
        var len = UInt32(body.count).bigEndian
        buffer.append(Data(bytes: &len, count: 4))
        buffer.append(Data([0x00, 0x00])) // flags
        buffer.append(body)
    }
}
