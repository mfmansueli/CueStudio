//
//  MorphCutMaker.swift
//  Cue Studio
//

#if !targetEnvironment(simulator)
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import VideoToolbox
import Vision

/// The morph cut on an iPhone (`MorphCutMaking`; the frame processors don't exist in the Simulator): for each cut that may morph
/// (`MorphCutPlan`), in order, the real frames on each side are read, the face found in each and the optical flow between them
/// measured; the gate (`MorphCutGate`) passes it or keeps the plain cut, until `MorphCutPlan.limit` pass. The frames of a join that
/// passed are made when the compositor reaches it (`MorphFrames`): the same two frames, VideoToolbox's low-latency interpolation,
/// back in the recording's own pixel format.
nonisolated struct MorphCutMaker: MorphCutMaking {
    /// A recording a join plays: its file, its stored size and how its frames turn upright.
    private struct Recording: Sendable {
        let url: URL
        let width: Int
        let height: Int
        let orientation: CGImagePropertyOrientation
    }

    func morphs(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async -> MorphFrames? {
        let edit = plan.drawn
        var recordings: [UUID?: Recording] = [:]
        recordings[nil] = await Self.recording(at: take)
        for source in edit.sources where edit.timeline.segments.contains(where: { $0.sourceID == source.id }) {
            recordings[source.id] = await Self.recording(at: EditMediaFiles.url(for: source.fileName))
        }
        let candidates = MorphCutPlan.joins(in: edit, frameRate: frameRate) { id in
            guard let recording = recordings[id] else { return .infinity }
            // The larger of the recording's and the export's: a 4K recording, or a 4K export, keeps the plain cut.
            let own = Double(min(recording.width, recording.height))
            return max(own, shortSide ?? own)
        }
        var passed: [MorphCutPlan.Join] = []
        for join in candidates where passed.count < MorphCutPlan.limit {
            guard !Task.isCancelled else { return nil }
            guard let recording = recordings[join.recording] else { continue }
            if await Self.passes(join, in: recording) { passed.append(join) }
        }
        guard !passed.isEmpty else { return nil }
        let joined = recordings
        return MorphFrames(frameRate: frameRate, joins: passed) { join in
            guard let recording = joined[join.recording] else { return nil }
            return Self.waiting { await Self.frames(for: join, in: recording) }?.buffers
        }
    }

    // MARK: - The gate

    /// Whether the picture lets `join` morph: a face on both sides, the flow explaining it and almost all the picture, the face
    /// barely moving or turning (the lab's measures, `MorphCutGate`).
    private static func passes(_ join: MorphCutPlan.Join, in recording: Recording) async -> Bool {
        guard let a = await frame(of: recording.url, at: join.before), let b = await frame(of: recording.url, at: join.after),
              let faceA = face(in: a.buffer, orientation: recording.orientation),
              let faceB = face(in: b.buffer, orientation: recording.orientation),
              let renderer = try? MorphCutRenderer(width: recording.width, height: recording.height) else { return false }
        let box = MorphCutPlan.storedBox(faceA.box.union(faceB.box), orientation: recording.orientation)
        guard let flow = try? await renderer.flow(from: a.buffer, to: b.buffer, face: box) else { return false }
        let verdict = MorphCutGate.verdict(
            faceUnexplained: flow.faceInconsistency, pictureUnexplained: flow.inconsistency,
            move: faceA.shift(to: faceB).move, turn: faceA.turn(to: faceB)
        )
        return verdict.0 == .morph
    }

    /// The face Vision finds in the upright picture (the largest), nil when none.
    private static func face(in buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> JoinFace? {
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:]).perform([request])
        guard let face = (request.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return nil }
        func openness(_ region: VNFaceLandmarkRegion2D?) -> Double {
            guard let points = region?.normalizedPoints, points.count >= 4 else { return 0 }
            let xs = points.map(\.x), ys = points.map(\.y)
            let width = (xs.max() ?? 0) - (xs.min() ?? 0)
            let height = ((ys.max() ?? 0) - (ys.min() ?? 0)) * face.boundingBox.height / max(0.001, face.boundingBox.width)
            return width > 0 ? Double(height / width) : 0
        }
        return JoinFace(
            box: face.boundingBox, yaw: face.yaw?.doubleValue, roll: face.roll?.doubleValue, pitch: face.pitch?.doubleValue,
            leftEye: openness(face.landmarks?.leftEye), rightEye: openness(face.landmarks?.rightEye),
            mouth: openness(face.landmarks?.innerLips)
        )
    }

    // MARK: - The frames

    /// A frame passed between tasks.
    private final class Picture: @unchecked Sendable {
        let buffer: CVPixelBuffer
        init(_ buffer: CVPixelBuffer) { self.buffer = buffer }
    }

    /// A join's frames, passed between tasks.
    private final class Made: @unchecked Sendable {
        let buffers: [CVPixelBuffer]
        init(_ buffers: [CVPixelBuffer]) { self.buffers = buffers }
    }

    /// The frames between the join's two real frames, as the recording stores its frames (32BGRA, its size, its color).
    private static func frames(for join: MorphCutPlan.Join, in recording: Recording) async -> Made? {
        guard let a = await frame(of: recording.url, at: join.before), let b = await frame(of: recording.url, at: join.after),
              let renderer = try? MorphCutRenderer(width: recording.width, height: recording.height),
              let made = try? await renderer.frames(between: a.buffer, and: b.buffer, count: MorphCutPlan.count, method: .lowLatency)
        else { return nil }
        var transfer: VTPixelTransferSession?
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &transfer)
        guard let transfer else { return nil }
        defer { VTPixelTransferSessionInvalidate(transfer) }
        let attributes: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
        var frames: [CVPixelBuffer] = []
        for buffer in made {
            var out: CVPixelBuffer?
            CVPixelBufferCreate(nil, recording.width, recording.height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &out)
            guard let out else { return nil }
            // The real frame's color: the made frames sit between real ones and must not shift.
            CVBufferPropagateAttachments(a.buffer, out)
            guard VTPixelTransferSessionTransferImage(transfer, from: buffer, to: out) == noErr else { return nil }
            frames.append(out)
        }
        return Made(frames)
    }

    /// The frame showing at `time` (seconds of the recording) as the compositor gets it: 32BGRA, as stored.
    private static func frame(of url: URL, at time: TimeInterval) async -> Picture? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        output.alwaysCopiesSampleData = false
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: max(0, time - 0.5), preferredTimescale: 6000), duration: CMTime(seconds: 1, preferredTimescale: 6000)
        )
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }
        defer { reader.cancelReading() }
        var shown: CVPixelBuffer?
        while let sample = output.copyNextSampleBuffer() {
            guard sample.presentationTimeStamp.seconds <= time + 0.000_5 else { break }
            if let image = sample.imageBuffer { shown = image }
        }
        return shown.map(Picture.init)
    }

    private static func recording(at url: URL) async -> Recording? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) else { return nil }
        return Recording(
            url: url, width: Int(size.width.rounded()), height: Int(size.height.rounded()),
            orientation: MorphCutPlan.orientation(of: transform)
        )
    }

    /// `work` waited for on this thread: the compositor asks for a frame and draws it before the next.
    private static func waiting(_ work: @escaping @Sendable () async -> Made?) -> Made? {
        final class Box: @unchecked Sendable { var value: Made? }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            box.value = await work()
            done.signal()
        }
        done.wait()
        return box.value
    }
}
#endif
