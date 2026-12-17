//
//  JoinClipWriter.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation

/// A short clip for people to watch: frames (any size, scaled to `width` wide) at `frameRate` and mono sound, written as an H.264
/// and AAC MP4. The lab's before and after of a join.
@MainActor
enum JoinClipWriter {
    static func write(
        frames: [CVPixelBuffer], frameRate: Int = 30, sound: [Float], rate: Double, width: Int = 720, to url: URL, context: CIContext
    ) async throws {
        guard let first = frames.first else { return }
        try? FileManager.default.removeItem(at: url)
        let height = (Int(Double(width) * Double(CVPixelBufferGetHeight(first)) / Double(CVPixelBufferGetWidth(first))) + 1) & ~1
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_000_000],
        ])
        let attributes = CVPixelBufferCreationAttributes(
            pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA), size: CVImageSize(width: width, height: height)
        )
        let pixels = writer.inputPixelBufferReceiver(for: video, pixelBufferAttributes: attributes)
        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 128_000,
        ])
        let sounds = writer.inputReceiver(for: audio)
        // The sound's chunks first, so the frames and the sound can go in side by side: the writer interleaves them and waits for
        // the input behind (all the frames before any sound never finished, 17/12).
        let length = min(sound.count, Int(Double(frames.count) / Double(frameRate) * rate))
        let format = try soundFormat(rate: rate)
        let chunks = Array(stride(from: 0, to: length, by: 1024))
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        var nextChunk = 0
        for (index, frame) in frames.enumerated() {
            let time = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(frameRate))
            while nextChunk < chunks.count, Double(chunks[nextChunk]) / rate <= time.seconds + 0.25 {
                if let sample = chunk(sound, from: chunks[nextChunk], count: min(1024, length - chunks[nextChunk]), format: format, rate: rate) {
                    try await sounds.append(CMReadySampleBuffer(unsafeBuffer: sample))
                }
                nextChunk += 1
            }
            var out: CVPixelBuffer?
            CVPixelBufferCreate(
                nil, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &out
            )
            guard let out else { continue }
            let image = CIImage(cvPixelBuffer: frame)
            let scaled = image.transformed(by: CGAffineTransform(scaleX: Double(width) / image.extent.width, y: Double(height) / image.extent.height))
            context.render(scaled, to: out)
            try await pixels.append(CVReadOnlyPixelBuffer(unsafeBuffer: out), with: time)
        }
        pixels.finish()
        for start in chunks[nextChunk...] {
            if let sample = chunk(sound, from: start, count: min(1024, length - start), format: format, rate: rate) {
                try await sounds.append(CMReadySampleBuffer(unsafeBuffer: sample))
            }
        }
        sounds.finish()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames.count), timescale: CMTimeScale(frameRate)))
        await writer.finishWriting()
        if writer.status == .failed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    /// Mono 32-bit float PCM at `rate`.
    private static func soundFormat(rate: Double) throws -> CMAudioFormatDescription {
        var format: CMAudioFormatDescription?
        var description = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0
        )
        CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil,
            formatDescriptionOut: &format
        )
        guard let format else { throw CocoaError(.fileWriteUnknown) }
        return format
    }

    /// `count` samples of `sound` from `start`, made fresh each time so the receiver can take it.
    private nonisolated static func chunk(_ sound: [Float], from start: Int, count: Int, format: CMAudioFormatDescription, rate: Double) -> CMSampleBuffer? {
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: count * 4, blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
            dataLength: count * 4, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
        )
        guard let block else { return nil }
        sound[start..<(start + count)].withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            _ = CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: count * 4)
        }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count,
            presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: CMTimeScale(rate)), packetDescriptions: nil,
            sampleBufferOut: &sample
        )
        return sample
    }
}
