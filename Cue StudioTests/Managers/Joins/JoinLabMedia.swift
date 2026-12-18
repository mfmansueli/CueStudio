//
//  JoinLabMedia.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox
@testable import Cue_Studio

/// What the join lab reads and writes on the iPhone: hard links to the takes in the app's `Takes` (only read, never changed; the
/// links go after), their frames and sound, and the lab's own folder in Documents (`JoinLab/<suite>`, made again each run, the
/// only thing the lab deletes). Nothing here logs what is said in a take.
enum JoinLabMedia {
    /// A frame copied out of the reader, carried out of its closure (the copy is only this lab's).
    private struct Copied: @unchecked Sendable {
        let time: TimeInterval
        let buffer: CVPixelBuffer
    }

    /// Hard links to every take, newest first (copies when a link can't be made).
    static func linkedTakes() throws -> [URL] {
        try MotionAnalysisDeviceTests.newestTakes(50).map { original in
            let link = URL.temporaryDirectory.appending(path: "joinlab-\(UUID().uuidString).\(original.pathExtension)")
            do {
                try FileManager.default.linkItem(at: original, to: link)
            } catch {
                try FileManager.default.copyItem(at: original, to: link)
            }
            return link
        }
    }

    /// What the lab knows of each take, newest first (as `linkedTakes`): its label (the script's title when it is one of the
    /// lab's own, "1 · Cabeça parada", else "take <n>"), its script, the lab's case number and when it was recorded.
    struct Entry {
        var label: String
        var script: String?
        var labCase: Int?
        var recorded: Double
    }

    static func catalog() -> [Entry] {
        let originals = MotionAnalysisDeviceTests.newestTakes(50)
        let library = URL.applicationSupportDirectory.appending(path: "Takes/takes.json")
        let list = (try? Data(contentsOf: library)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
        var byFile: [String: [String: Any]] = [:]
        for entry in list { if let name = entry["fileName"] as? String { byFile[name] = entry } }
        return originals.enumerated().map { index, url in
            let entry = byFile[url.lastPathComponent]
            let title = entry?["scriptTitle"] as? String ?? ""
            // Only the lab's own titles are written down (a digit, then " · "): never a creator's.
            let isLab = title.range(of: #"^\d+ · "#, options: .regularExpression) != nil
            let recorded = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
            let number = (entry?["number"] as? Int).map { " · take \($0)" } ?? ""
            let labCase = isLab ? String(title.prefix(while: \.isNumber)) : ""
            return Entry(
                label: isLab ? title + number : "take \(index)", script: entry?["scriptID"] as? String, labCase: Int(labCase), recorded: recorded
            )
        }
    }

    /// The joins between takes a creator makes: two recordings of the same script (or of the same lab case, whose parts may be
    /// scripts of their own), the older one first (part 1 then part 2, or a second try after the first). Freestyle takes aren't
    /// joined to anything.
    static func pairs(_ catalog: [Entry]) -> [(from: Int, to: Int)] {
        var byScript: [String: [Int]] = [:]
        for (index, entry) in catalog.enumerated() {
            if let key = entry.labCase.map({ "case \($0)" }) ?? entry.script { byScript[key, default: []].append(index) }
        }
        return byScript.values.flatMap { indices -> [(from: Int, to: Int)] in
            let ordered = indices.sorted { catalog[$0].recorded < catalog[$1].recorded }
            return zip(ordered, ordered.dropFirst()).map { (from: $0, to: $1) }
        }.sorted { $0.from > $1.from }
    }

    /// The takes of the lab's case `number` ("3 · …"), as indices into `catalog`.
    static func indices(ofCase number: Int, in catalog: [Entry]) -> [Int] {
        catalog.indices.filter { catalog[$0].labCase == number }
    }

    /// Those of `takes` at least `shortest` seconds long with a face at 30, 50 and 70 % of them (someone talking to the camera), in
    /// the order given, with their lengths.
    static func withFace(_ takes: [URL], shortest: TimeInterval) async throws -> [(url: URL, duration: TimeInterval)] {
        var found: [(url: URL, duration: TimeInterval)] = []
        for take in takes {
            let duration = try await AVURLAsset(url: take).load(.duration).seconds
            guard duration >= shortest, let recording = await JoinFrameReader.recording(at: take) else { continue }
            let faces = await JoinFrameReader.read(take, at: [0.3, 0.5, 0.7].map { $0 * duration }) {
                JoinFrameReader.face(in: $0, orientation: recording.orientation)
            }
            if faces.allSatisfy({ $0 != nil }) { found.append((take, duration)) }
        }
        return found
    }

    static func remove(_ links: [URL]) {
        for link in links { try? FileManager.default.removeItem(at: link) }
    }

    /// `Documents/JoinLab/<name>`, emptied.
    static func folder(_ name: String) throws -> URL {
        let folder = URL.documentsDirectory.appending(path: "JoinLab/\(name)", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The take's sound as mono 32-bit float at its own rate.
    static func samples(of url: URL) async throws -> (samples: [Float], rate: Double) {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return ([], 48_000) }
        let reader = try AVAssetReader(asset: asset)
        let rate = 48_000.0
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
        ])
        let provider = reader.outputProvider(for: output)
        try reader.start()
        var samples: [Float] = []
        while let ready = try await provider.next() {
            samples += ready.withUnsafeSampleBuffer { buffer -> [Float] in
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { return [] }
                let length = CMBlockBufferGetDataLength(block)
                var chunk = [Float](repeating: 0, count: length / MemoryLayout<Float>.size)
                chunk.withUnsafeMutableBytes { raw in
                    guard let base = raw.baseAddress else { return }
                    _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: base)
                }
                return chunk
            }
        }
        return (samples, rate)
    }

    /// Loudness (dBFS) every `interval` seconds.
    static func levels(_ samples: [Float], rate: Double, interval: TimeInterval = PauseFinder.interval) -> [Float] {
        let size = max(1, Int(rate * interval))
        return stride(from: 0, to: samples.count, by: size).map { start in
            let end = min(samples.count, start + size)
            var sum: Float = 0
            for index in start..<end { sum += samples[index] * samples[index] }
            let rms = (sum / Float(max(1, end - start))).squareRoot()
            return 20 * log10(max(rms, 1e-6))
        }
    }

    /// The video frames from `start` to `end` (seconds of the take), decoded to `pixelFormat`, as the file stores them (not rotated).
    static func frames(
        of url: URL, from start: TimeInterval, to end: TimeInterval, pixelFormat: OSType = kCVPixelFormatType_32BGRA
    ) async throws -> [(time: TimeInterval, buffer: CVPixelBuffer)] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return [] }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: max(0, start), preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600)
        )
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        let provider = reader.outputProvider(for: output)
        try reader.start()
        defer { reader.cancelReading() }
        var session: VTPixelTransferSession?
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session)
        guard let session else { throw CocoaError(.featureUnsupported) }
        defer { VTPixelTransferSessionInvalidate(session) }
        var frames: [(TimeInterval, CVPixelBuffer)] = []
        while let ready = try await provider.next() {
            // Copied out of the reader's pool: holding its own buffers would stall it.
            let frame = ready.withUnsafeSampleBuffer { sample -> Copied? in
                guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
                var copy: CVPixelBuffer?
                CVPixelBufferCreate(
                    nil, CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer), CVPixelBufferGetPixelFormatType(buffer),
                    [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &copy
                )
                guard let copy, VTPixelTransferSessionTransferImage(session, from: buffer, to: copy) == noErr else { return nil }
                return Copied(time: CMSampleBufferGetPresentationTimeStamp(sample).seconds, buffer: copy)
            }
            if let frame { frames.append((frame.time, frame.buffer)) }
        }
        return frames
    }

    /// How the take's frames turn upright.
    static func orientation(of url: URL) async throws -> CGImagePropertyOrientation {
        guard let track = try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first else { return .up }
        let transform = try await track.load(.preferredTransform)
        switch (transform.a, transform.b, transform.c, transform.d) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        case (0, 1, 1, 0): return .leftMirrored
        case (0, -1, -1, 0): return .rightMirrored
        case (-1, 0, 0, 1): return .upMirrored
        default: return .up
        }
    }

    /// A JPEG of `image` (sRGB, quality 0.8).
    static func writeJPEG(_ image: CIImage, to url: URL, context: CIContext) throws {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        try context.writeJPEGRepresentation(
            of: image, to: url, colorSpace: space,
            options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.8]
        )
    }

    /// A four-character code as text ("hvc1").
    static func fourCC(_ code: FourCharCode) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }
        return String(bytes: bytes, encoding: .ascii) ?? "\(code)"
    }
}
