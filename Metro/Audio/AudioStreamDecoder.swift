import AVFoundation
import Foundation
import MediaPlayer

/// Common PCM streaming interface ported from Musicolet-iOS so BOTH Sandbox files (`AVAudioFile`)
/// and local synced iTunes tracks (`ipod-library://` via `AVAssetReader`) pass through the exact same
/// `AVAudioEngine` DSP graph (`AVAudioUnitTimePitch` Speed & Pitch, 10-band `AVAudioUnitEQ`, ReplayGain, Crossfade).
protocol PCMStreamDecoder: AnyObject {
    var outputFormat: AVAudioFormat { get }
    var durationMs: Int64 { get }
    var isAtEnd: Bool { get }
    func seek(toMs timeMs: Int64)
    func readNextBuffer(frameCapacity: AVAudioFrameCount) -> AVAudioPCMBuffer?
    func close()
}

// MARK: - 1. Native AVAudioFile Decoder (Sandbox MP3, M4A/AAC/ALAC, FLAC, WAV, AIFF, CAF)

final class AVAudioFileStreamDecoder: PCMStreamDecoder {
    private let file: AVAudioFile
    private let converter: AVAudioConverter?
    private let sourceFormat: AVAudioFormat
    let outputFormat: AVAudioFormat
    let durationMs: Int64
    private(set) var isAtEnd: Bool = false

    init(url: URL) throws {
        self.file = try AVAudioFile(forReading: url)
        self.sourceFormat = file.processingFormat
        let sampleRate = sourceFormat.sampleRate > 0 ? sourceFormat.sampleRate : 44_100
        guard let canonical = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw NSError(domain: "MetroAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot create canonical stereo PCM format"])
        }
        self.outputFormat = canonical
        if sourceFormat.channelCount != 2 || sourceFormat.commonFormat != .pcmFormatFloat32 || sourceFormat.isInterleaved {
            self.converter = AVAudioConverter(from: sourceFormat, to: canonical)
        } else {
            self.converter = nil
        }
        let secs = Double(file.length) / sampleRate
        self.durationMs = max(0, Int64((secs * 1000.0).rounded()))
    }

    func seek(toMs timeMs: Int64) {
        let sr = sourceFormat.sampleRate > 0 ? sourceFormat.sampleRate : 44_100
        let targetFrame = AVAudioFramePosition((Double(max(0, timeMs)) / 1000.0) * sr)
        file.framePosition = min(max(0, targetFrame), file.length)
        isAtEnd = file.framePosition >= file.length
        converter?.reset()
    }

    func readNextBuffer(frameCapacity: AVAudioFrameCount) -> AVAudioPCMBuffer? {
        guard !isAtEnd, file.framePosition < file.length else {
            isAtEnd = true
            return nil
        }

        let remaining = AVAudioFrameCount(min(AVAudioFramePosition(frameCapacity), file.length - file.framePosition))
        guard remaining > 0 else {
            isAtEnd = true
            return nil
        }

        if let converter = converter {
            guard let srcBuf = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: remaining),
                  let dstBuf = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: remaining) else {
                isAtEnd = true
                return nil
            }
            do {
                try file.read(into: srcBuf, frameCount: remaining)
                if srcBuf.frameLength == 0 {
                    isAtEnd = true
                    return nil
                }
                var provided = false
                var error: NSError?
                converter.convert(to: dstBuf, error: &error) { _, outStatus in
                    if provided {
                        outStatus.pointee = .noDataNow
                        return nil
                    }
                    provided = true
                    outStatus.pointee = .haveData
                    return srcBuf
                }
                if dstBuf.frameLength == 0 {
                    isAtEnd = true
                    return nil
                }
                if file.framePosition >= file.length { isAtEnd = true }
                return dstBuf
            } catch {
                isAtEnd = true
                return nil
            }
        } else {
            guard let buf = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: remaining) else {
                isAtEnd = true
                return nil
            }
            do {
                try file.read(into: buf, frameCount: remaining)
                if buf.frameLength == 0 {
                    isAtEnd = true
                    return nil
                }
                if file.framePosition >= file.length { isAtEnd = true }
                return buf
            } catch {
                isAtEnd = true
                return nil
            }
        }
    }

    func close() {
        isAtEnd = true
    }
}

// MARK: - 2. AVAssetReader Decoder (iTunes Local `ipod-library://` DRM-free tracks!)

final class AVAssetReaderStreamDecoder: PCMStreamDecoder {
    private let asset: AVURLAsset
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    let outputFormat: AVAudioFormat
    let durationMs: Int64
    private(set) var isAtEnd: Bool = false

    private var leftoverLeft: [Float] = []
    private var leftoverRight: [Float] = []
    private var leftoverOffset: Int = 0

    init(assetURL: URL) throws {
        self.asset = AVURLAsset(url: assetURL)
        let secs = CMTimeGetSeconds(asset.duration)
        self.durationMs = secs.isFinite && secs > 0 ? Int64((secs * 1000.0).rounded()) : 0
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) else {
            throw NSError(domain: "MetroAudio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Cannot create 44.1kHz stereo format"])
        }
        self.outputFormat = fmt
        try rebuildReader(startMs: 0)
    }

    private func rebuildReader(startMs: Int64) throws {
        reader?.cancelReading()
        reader = nil
        output = nil
        leftoverLeft.removeAll(keepingCapacity: true)
        leftoverRight.removeAll(keepingCapacity: true)
        leftoverOffset = 0

        guard let track = asset.tracks(withMediaType: .audio).first else {
            throw NSError(domain: "MetroAudio", code: 3, userInfo: [NSLocalizedDescriptionKey: "No audio track found in iTunes asset"])
        }
        let newReader = try AVAssetReader(asset: asset)
        if startMs > 0 {
            let start = CMTime(value: startMs, timescale: 1000)
            newReader.timeRange = CMTimeRange(start: start, duration: .positiveInfinity)
        }

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: true
        ]
        let trackOutput = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        trackOutput.alwaysCopiesSampleData = false
        guard newReader.canAdd(trackOutput) else {
            throw NSError(domain: "MetroAudio", code: 4, userInfo: [NSLocalizedDescriptionKey: "AVAssetReader cannot read this iTunes track"])
        }
        newReader.add(trackOutput)
        guard newReader.startReading() else {
            throw newReader.error ?? NSError(domain: "MetroAudio", code: 5, userInfo: [NSLocalizedDescriptionKey: "AVAssetReader failed to start"])
        }
        self.reader = newReader
        self.output = trackOutput
        self.isAtEnd = false
    }

    func seek(toMs timeMs: Int64) {
        do {
            try rebuildReader(startMs: max(0, timeMs))
        } catch {
            isAtEnd = true
        }
    }

    func readNextBuffer(frameCapacity: AVAudioFrameCount) -> AVAudioPCMBuffer? {
        guard !isAtEnd else { return nil }
        let wanted = Int(frameCapacity)

        while (leftoverLeft.count - leftoverOffset) < wanted {
            guard let output = output, let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }
            appendSampleBuffer(sampleBuffer)
        }

        let available = leftoverLeft.count - leftoverOffset
        if available <= 0 {
            isAtEnd = true
            return nil
        }

        let framesToEmit = min(wanted, available)
        guard let pcm = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: AVAudioFrameCount(framesToEmit)),
              let chData = pcm.floatChannelData else {
            isAtEnd = true
            return nil
        }
        pcm.frameLength = AVAudioFrameCount(framesToEmit)
        for i in 0..<framesToEmit {
            chData[0][i] = leftoverLeft[leftoverOffset + i]
            chData[1][i] = leftoverRight[leftoverOffset + i]
        }
        leftoverOffset += framesToEmit
        if leftoverOffset >= leftoverLeft.count {
            leftoverLeft.removeAll(keepingCapacity: true)
            leftoverRight.removeAll(keepingCapacity: true)
            leftoverOffset = 0
        }
        return pcm
    }

    private func appendSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        let numSamples = CMSampleBufferGetNumSamples(sampleBuffer)
        guard numSamples > 0 else { return }

        var blockBuffer: CMBlockBuffer?
        var bufferListSizeNeeded = 0
        CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: &bufferListSizeNeeded,
            bufferListOut: nil,
            bufferListSize: 0,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: nil
        )
        guard bufferListSizeNeeded > 0 else { return }
        let rawABL = UnsafeMutableRawPointer.allocate(
            byteCount: bufferListSizeNeeded,
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawABL.deallocate() }
        let ablPtr = rawABL.bindMemory(to: AudioBufferList.self, capacity: 1)

        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: ablPtr,
            bufferListSize: bufferListSizeNeeded,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else { return }

        let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
        guard !abl.isEmpty, let leftData = abl[0].mData else { return }
        let leftFloats = leftData.bindMemory(to: Float.self, capacity: numSamples)

        if abl.count >= 2, let rightData = abl[1].mData {
            let rightFloats = rightData.bindMemory(to: Float.self, capacity: numSamples)
            for i in 0..<numSamples {
                leftoverLeft.append(leftFloats[i])
                leftoverRight.append(rightFloats[i])
            }
        } else {
            for i in 0..<numSamples {
                let s = leftFloats[i]
                leftoverLeft.append(s)
                leftoverRight.append(s)
            }
        }
    }

    func close() {
        isAtEnd = true
        reader?.cancelReading()
        reader = nil
        output = nil
    }
}

enum MetroAudioDecoderFactory {
    static func openDecoder(for song: Song) throws -> PCMStreamDecoder {
        switch song.source {
        case .sandbox:
            guard let url = song.fileURL else {
                throw NSError(domain: "MetroAudio", code: 10, userInfo: [NSLocalizedDescriptionKey: "Missing sandbox audio file URL"])
            }
            if let av = try? AVAudioFileStreamDecoder(url: url) {
                return av
            }
            return try AVAssetReaderStreamDecoder(assetURL: url)
        case .iTunes:
            var resolvedURL = song.fileURL
            if let pid = song.persistentMediaID {
                let pred = MPMediaPropertyPredicate(value: pid, forProperty: MPMediaItemPropertyPersistentID)
                let query = MPMediaQuery(filterPredicates: [pred])
                if let item = query.items?.first, !item.hasProtectedAsset, let url = item.assetURL {
                    resolvedURL = url
                }
            }
            guard let assetURL = resolvedURL else {
                throw NSError(domain: "MetroAudio", code: 11, userInfo: [NSLocalizedDescriptionKey: "Missing iTunes asset URL"])
            }
            return try AVAssetReaderStreamDecoder(assetURL: assetURL)
        }
    }
}
