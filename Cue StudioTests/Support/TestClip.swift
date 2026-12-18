//
//  TestClip.swift
//  Cue StudioTests
//

import AVFoundation
import CoreGraphics
import Foundation
import Testing

/// Short test videos where every second has its own color and, optionally, its own loudness, so
/// a test can tell exactly which parts of the recording ended up in a player or an export.
enum TestClip {
    /// RGB of each second, in order (then repeating).
    static let colors: [[Int]] = [
        [220, 40, 40], [40, 200, 60], [40, 80, 220], [230, 210, 40], [200, 60, 200], [40, 200, 200],
    ]
    static let sampleRate = 44_100
    private static let framesPerSecond: Int32 = 30

    /// A portrait clip `seconds` long. With `loudSeconds`, it has a mono sound track: a tone during
    /// those seconds (`noise`: a room's hiss instead, the same in every clip), silence during the others. Written again if the
    /// writer sticks (`FootageWriting`).
    static func make(seconds: Int, loudSeconds: Set<Int>? = nil, noise: Bool = false, width: Int = 360, height: Int = 640) async throws -> URL {
        try await FootageWriting.withRetry(patience: .seconds(20 + seconds)) {
            try await write(seconds: seconds, loudSeconds: loudSeconds, noise: noise, width: width, height: height)
        }
    }

    private static func write(seconds: Int, loudSeconds: Set<Int>?, noise: Bool, width: Int, height: Int) async throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "clip-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        let videoReceiver = writer.inputPixelBufferReceiver(for: video, pixelBufferAttributes: CVPixelBufferCreationAttributes(
            pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA),
            size: CVImageSize(width: width, height: height)
        ))
        var audioReceiver: AVAssetWriterInput.SampleBufferReceiver?
        if loudSeconds != nil {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 96_000,
            ])
            audioReceiver = writer.inputReceiver(for: input)
        }
        try writer.start()
        writer.startSession(atSourceTime: .zero)

        let frames = seconds * Int(framesPerSecond)
        // The writer interleaves the tracks and may hold one back until the other catches up, so
        // both are fed at once: each append waits only for its own input.
        async let videoFed: Void = feedVideo(videoReceiver, frames: frames)
        async let audioFed: Void = feedAudio(audioReceiver, frames: frames, loudSeconds: loudSeconds ?? [], noise: noise)
        _ = try await (videoFed, audioFed)
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        await writer.finishWriting()
        #expect(writer.status == .completed)
        return url
    }

    // MARK: - Reading back

    /// Which second of the clip the frame at `time` shows, by its color; nil when it matches none.
    static func second(shownAt time: TimeInterval, in url: URL) async throws -> Int? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
        let rgb = try centerColor(of: image)
        return colors.firstIndex { zip($0, rgb).allSatisfy { abs($0 - $1) <= 30 } }
    }

    /// Loudness between `start` and `end` in dBFS (about -12 for the tone, far below -40 for
    /// silence).
    static func loudness(of url: URL, from start: TimeInterval, to end: TimeInterval) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        let provider = reader.outputProvider(for: output)
        try reader.start()
        var sum = 0.0
        var count = 0
        while let buffer = try await provider.next() {
            let samples = buffer.withUnsafeSampleBuffer { buffer -> [Int16] in
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { return [] }
                let length = CMBlockBufferGetDataLength(block)
                var samples = [Int16](repeating: 0, count: length / 2)
                samples.withUnsafeMutableBytes { bytes in
                    _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: bytes.baseAddress!)
                }
                return samples
            }
            for sample in samples {
                let value = Double(sample) / Double(Int16.max)
                sum += value * value
            }
            count += samples.count
        }
        guard count > 0, sum > 0 else { return -160 }
        return 20 * log10((sum / Double(count)).squareRoot())
    }

    // MARK: - Writing

    /// Every frame, one color per second, finishing the track right away: otherwise the writer
    /// keeps waiting for more of it before taking the rest of the other one.
    private static func feedVideo(_ receiver: AVAssetWriterInput.PixelBufferReceiver, frames: Int) async throws {
        let pool = try #require(receiver.pixelBufferPool)
        for frame in 0..<frames {
            let buffer = try pixelBuffer(color: colors[frame / Int(framesPerSecond) % colors.count], pool: pool)
            try await receiver.append(buffer, with: CMTime(value: CMTimeValue(frame), timescale: framesPerSecond))
        }
        receiver.finish()
    }

    /// One chunk of sound per video frame, if the clip has a sound track.
    static func feedAudio(_ receiver: AVAssetWriterInput.SampleBufferReceiver?, frames: Int, loudSeconds: Set<Int>, noise: Bool = false) async throws {
        guard let receiver else { return }
        let samplesPerFrame = sampleRate / Int(framesPerSecond)
        for chunk in 0..<frames {
            let sample = try #require(audioBuffer(start: chunk * samplesPerFrame, count: samplesPerFrame, loudSeconds: loudSeconds, noise: noise))
            try await receiver.append(CMReadySampleBuffer(unsafeBuffer: sample))
        }
        receiver.finish()
    }

    private static func pixelBuffer(color: [Int], pool: CVMutablePixelBuffer.Pool) throws -> CVReadOnlyPixelBuffer {
        var buffer = try pool.makeMutablePixelBuffer()
        var bgra: [UInt8] = [UInt8(color[2]), UInt8(color[1]), UInt8(color[0]), 255]
        buffer.accessUnsafeMutableRawPlaneBytes { planes in
            guard let plane = planes.first, let base = plane.bytes.baseAddress else { return }
            let rowLength = plane.properties.size.width * 4
            for row in 0..<plane.properties.size.height {
                memset_pattern4(base.advanced(by: row * plane.properties.bytesPerRow), &bgra, rowLength)
            }
        }
        return CVReadOnlyPixelBuffer(buffer)
    }

    /// 16-bit mono PCM: a 440 Hz tone in the loud seconds, silence in the others.
    private static func audioBuffer(start: Int, count: Int, loudSeconds: Set<Int>, noise: Bool) -> CMSampleBuffer? {
        var description = AudioStreamBasicDescription(
            mSampleRate: Float64(sampleRate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
            mBitsPerChannel: 16, mReserved: 0
        )
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0,
            magicCookie: nil, extensions: nil, formatDescriptionOut: &format
        )
        let samples: [Int16] = (0..<count).map { offset in
            let index = start + offset
            guard loudSeconds.contains(index / sampleRate) else { return 0 }
            guard noise else { return Int16(sin(2 * Double.pi * 440 * Double(index) / Double(sampleRate)) * 12_000) }
            // White noise from the sample's index (a hash), so every clip has the same.
            var value = UInt64(index) &* 0x9E37_79B9_7F4A_7C15
            value = (value ^ (value >> 31)) &* 0xBF58_476D_1CE4_E5B9
            return Int16(truncatingIfNeeded: Int(value >> 52) - 2_048) * 3
        }
        let length = count * 2
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: length, flags: 0, blockBufferOut: &block
        )
        guard let format, let block else { return nil }
        samples.withUnsafeBytes { bytes in
            _ = CMBlockBufferReplaceDataBytes(with: bytes.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: length)
        }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count,
            presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: CMTimeScale(sampleRate)),
            packetDescriptions: nil, sampleBufferOut: &sample
        )
        return sample
    }

    static func centerColor(of image: CGImage) throws -> [Int] {
        let width = image.width, height = image.height
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let offset = (height / 2) * width * 4 + (width / 2) * 4
        return [Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2])]
    }
}
