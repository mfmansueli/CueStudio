//
//  MorphCutRenderer.swift
//  Cue Studio
//

import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

#if !targetEnvironment(simulator)
/// The frames between the last frame before a cut and the first after it, made by VideoToolbox's frame processors (iOS 26+, the
/// Neural Engine and the GPU; there are none in the Simulator), and the optical flow between the two that says whether they can
/// be made. A lab engine: the editor doesn't use it yet.
nonisolated final class MorphCutRenderer {
    enum Method: String, CaseIterable, Sendable {
        /// `VTLowLatencyFrameInterpolation`: phases at k / 2ⁿ only.
        case lowLatency
        /// `VTFrameRateConversion` at its quality setting, flow computed inside.
        case frameRateConversion
    }

    enum RenderError: Error {
        case unsupported(String)
        case noBuffer
        case refused
    }

    /// What the optical flow from one frame to the other says.
    struct FlowSummary: Hashable, Sendable {
        /// Mean motion in pixels (of the frame size the flow ran at), in the face box and outside it.
        var faceMotion: Double
        var backgroundMotion: Double
        /// Share of the face box where the forward and backward flows disagree by more than 1 px: what the flow can't explain
        /// (something appears, closes or turns), where an in-between frame smears.
        var faceInconsistency: Double
        var inconsistency: Double
    }

    let width: Int
    let height: Int
    private let transfer: VTPixelTransferSession

    init(width: Int, height: Int) throws {
        self.width = width
        self.height = height
        var session: VTPixelTransferSession?
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session)
        guard let session else { throw RenderError.unsupported("pixel transfer") }
        transfer = session
    }

    deinit { VTPixelTransferSessionInvalidate(transfer) }

    /// `count` frames evenly between `from` and `to` (phases i / (count + 1)); the low-latency method gives the nearest of
    /// its own phases.
    func frames(between from: CVPixelBuffer, and to: CVPixelBuffer, count: Int, method: Method) async throws -> [CVPixelBuffer] {
        let processor = VTFrameProcessor()
        switch method {
        case .lowLatency:
            let levels = max(1, Int(ceil(log2(Double(count + 1)))))
            guard let configuration = VTLowLatencyFrameInterpolationConfiguration(
                frameWidth: width, frameHeight: height, numberOfInterpolatedFrames: levels
            ) else { throw RenderError.unsupported("low latency \(width)×\(height)") }
            try processor.startSession(configuration: configuration)
            defer { processor.endSession() }
            let steps = Double(1 << levels)
            let phases = (1...count).map { index in Float((Double(index) / Double(count + 1) * steps).rounded() / steps) }
                .map { min(max($0, Float(1 / steps)), Float(1 - 1 / steps)) }
            let source = try frame(to, attributes: configuration.sourcePixelBufferAttributes, time: 1)
            let previous = try frame(from, attributes: configuration.sourcePixelBufferAttributes, time: 0)
            let destinations = try phases.map { try frame(nil, attributes: configuration.destinationPixelBufferAttributes, time: Double($0)) }
            guard let parameters = VTLowLatencyFrameInterpolationParameters(
                sourceFrame: source, previousFrame: previous, interpolationPhase: phases, destinationFrames: destinations
            ) else { throw RenderError.refused }
            try await run(processor, parameters)
            return destinations.map(\.buffer)
        case .frameRateConversion:
            guard let configuration = VTFrameRateConversionConfiguration(
                frameWidth: width, frameHeight: height, usePrecomputedFlow: false, qualityPrioritization: .quality, revision: .revision1
            ) else { throw RenderError.unsupported("frame rate conversion \(width)×\(height)") }
            try processor.startSession(configuration: configuration)
            defer { processor.endSession() }
            let phases = (1...count).map { Float(Double($0) / Double(count + 1)) }
            let source = try frame(from, attributes: configuration.sourcePixelBufferAttributes, time: 0)
            let next = try frame(to, attributes: configuration.sourcePixelBufferAttributes, time: 1)
            let destinations = try phases.map { try frame(nil, attributes: configuration.destinationPixelBufferAttributes, time: Double($0)) }
            guard let parameters = VTFrameRateConversionParameters(
                sourceFrame: source, nextFrame: next, opticalFlow: nil, interpolationPhase: phases, submissionMode: .random,
                destinationFrames: destinations
            ) else { throw RenderError.refused }
            try await run(processor, parameters)
            return destinations.map(\.buffer)
        }
    }

    /// The optical flow from `from` to `to` and back, summed up inside `face` (0…1 of the stored frame, origin top left) and
    /// outside it.
    func flow(from: CVPixelBuffer, to: CVPixelBuffer, face: CGRect) async throws -> FlowSummary {
        guard let configuration = VTOpticalFlowConfiguration(
            frameWidth: width, frameHeight: height, qualityPrioritization: .quality, revision: .revision1
        ) else { throw RenderError.unsupported("optical flow \(width)×\(height)") }
        let processor = VTFrameProcessor()
        try processor.startSession(configuration: configuration)
        defer { processor.endSession() }
        let source = try frame(from, attributes: configuration.sourcePixelBufferAttributes, time: 0)
        let next = try frame(to, attributes: configuration.sourcePixelBufferAttributes, time: 1)
        let forward = try buffer(attributes: configuration.destinationPixelBufferAttributes, keepsSize: true)
        let backward = try buffer(attributes: configuration.destinationPixelBufferAttributes, keepsSize: true)
        guard let destination = VTFrameProcessorOpticalFlow(forwardFlow: forward, backwardFlow: backward),
              let parameters = VTOpticalFlowParameters(sourceFrame: source, nextFrame: next, submissionMode: .random, destinationOpticalFlow: destination)
        else { throw RenderError.refused }
        try await run(processor, parameters)
        return Self.summary(forward: forward, backward: backward, face: face)
    }

    // MARK: - Buffers

    private func run(_ processor: VTFrameProcessor, _ parameters: any VTFrameProcessorParameters) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            processor.process(parameters: parameters) { _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    /// `buffer` copied (and scaled) into a new buffer the processor accepts, or an empty one when nil.
    /// A new buffer as `attributes` describe it, at the renderer's size unless `keepsSize` and they name one.
    private func buffer(attributes: [String: Any], keepsSize: Bool = false) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?
        var wanted = attributes
        var size = (width, height)
        if keepsSize, let wide = (attributes[kCVPixelBufferWidthKey as String] as? NSNumber)?.intValue,
           let high = (attributes[kCVPixelBufferHeightKey as String] as? NSNumber)?.intValue {
            size = (wide, high)
        }
        wanted[kCVPixelBufferWidthKey as String] = size.0
        wanted[kCVPixelBufferHeightKey as String] = size.1
        let format = (attributes[kCVPixelBufferPixelFormatTypeKey as String] as? [NSNumber])?.first?.uint32Value
            ?? (attributes[kCVPixelBufferPixelFormatTypeKey as String] as? NSNumber)?.uint32Value
            ?? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let status = CVPixelBufferCreate(nil, size.0, size.1, format, wanted as CFDictionary, &made)
        guard status == kCVReturnSuccess, let made else { throw RenderError.noBuffer }
        return made
    }

    private func frame(_ buffer: CVPixelBuffer?, attributes: [String: Any], time: Double) throws -> VTFrameProcessorFrame {
        let made = try self.buffer(attributes: attributes)
        if let buffer {
            let copied = VTPixelTransferSessionTransferImage(transfer, from: buffer, to: made)
            guard copied == noErr else { throw RenderError.unsupported("transfer \(copied)") }
        }
        guard let frame = VTFrameProcessorFrame(buffer: made, presentationTimeStamp: CMTime(seconds: time, preferredTimescale: 600))
        else { throw RenderError.refused }
        return frame
    }

    /// Every 4th pixel each way: a summary, read straight from the buffers (copying 2 million values first is seconds unoptimized).
    private static func summary(forward: CVPixelBuffer, backward: CVPixelBuffer, face: CGRect) -> FlowSummary {
        CVPixelBufferLockBaseAddress(forward, .readOnly)
        CVPixelBufferLockBaseAddress(backward, .readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(forward, .readOnly)
            CVPixelBufferUnlockBaseAddress(backward, .readOnly)
        }
        let width = CVPixelBufferGetWidth(forward), height = CVPixelBufferGetHeight(forward)
        guard let forwardBase = CVPixelBufferGetBaseAddress(forward), let backwardBase = CVPixelBufferGetBaseAddress(backward),
              CVPixelBufferGetWidth(backward) == width, CVPixelBufferGetHeight(backward) == height else {
            return FlowSummary(faceMotion: -1, backgroundMotion: -1, faceInconsistency: -1, inconsistency: -1)
        }
        let half = CVPixelBufferGetPixelFormatType(forward) == kCVPixelFormatType_TwoComponent16Half
        let forwardRow = CVPixelBufferGetBytesPerRow(forward), backwardRow = CVPixelBufferGetBytesPerRow(backward)
        func vector(_ base: UnsafeMutableRawPointer, row: Int, x: Int, y: Int) -> (Double, Double) {
            let pointer = base.advanced(by: y * row)
            if half {
                let values = pointer.assumingMemoryBound(to: Float16.self)
                return (Double(values[x * 2]), Double(values[x * 2 + 1]))
            }
            let values = pointer.assumingMemoryBound(to: Float.self)
            return (Double(values[x * 2]), Double(values[x * 2 + 1]))
        }
        let box = CGRect(x: face.minX * Double(width), y: face.minY * Double(height), width: face.width * Double(width), height: face.height * Double(height))
        var faceMotion = 0.0, backgroundMotion = 0.0, faceCount = 0.0, backgroundCount = 0.0
        var faceBad = 0.0, bad = 0.0, total = 0.0
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let (dx, dy) = vector(forwardBase, row: forwardRow, x: x, y: y)
                let motion = (dx * dx + dy * dy).squareRoot()
                let inside = box.contains(CGPoint(x: Double(x), y: Double(y)))
                if inside { faceMotion += motion; faceCount += 1 } else { backgroundMotion += motion; backgroundCount += 1 }
                let tx = Int((Double(x) + dx).rounded()), ty = Int((Double(y) + dy).rounded())
                var disagrees = true
                if tx >= 0, ty >= 0, tx < width, ty < height {
                    let (bx, by) = vector(backwardBase, row: backwardRow, x: tx, y: ty)
                    disagrees = ((dx + bx) * (dx + bx) + (dy + by) * (dy + by)).squareRoot() > 1
                }
                if disagrees { bad += 1; if inside { faceBad += 1 } }
                total += 1
            }
        }
        return FlowSummary(
            faceMotion: faceMotion / max(1, faceCount), backgroundMotion: backgroundMotion / max(1, backgroundCount),
            faceInconsistency: faceBad / max(1, faceCount), inconsistency: bad / max(1, total)
        )
    }
}
#endif
