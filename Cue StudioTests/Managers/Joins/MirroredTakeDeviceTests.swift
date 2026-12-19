//
//  MirroredTakeDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation
import ImageIO
import Testing
@testable import Cue_Studio

#if !targetEnvironment(simulator)
/// A recording stored mirrored and sideways (as a front camera can store it: transform (0, 1, 1, 0), `.leftMirrored`) turns upright for
/// the joins (`MorphCutPlan.orientation`, `JoinFrameReader`): the gate finds the face in it. Made from a copy of 3 s of one of this
/// iPhone's takes with a face (the take is only read; the copy is the test's, in its temporary folder), each frame stored so that
/// turned `.leftMirrored` it is the take's upright frame again.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device MirroredTakeDeviceTests`.
@MainActor
@Suite("Join lab: a mirrored recording", .serialized, .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil))
struct MirroredTakeDeviceTests {
    /// The front camera's mirrored, sideways transform.
    private let mirrored = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)

    /// 3 s of `take` from `start`, upright at 540 × 960, written stored the other way round with `mirrored` on its track.
    private func mirroredCopy(of take: URL, from start: TimeInterval) async throws -> URL {
        let recording = try #require(await JoinFrameReader.recording(at: take))
        let asset = AVURLAsset(url: take)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), duration: CMTime(seconds: 3, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        let provider = reader.outputProvider(for: output)
        // Stored 960 wide and 540 tall: turned .leftMirrored (a transpose), it stands 540 × 960.
        let url = URL.temporaryDirectory.appending(path: "mirrored-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 960, AVVideoHeightKey: 540,
        ])
        input.transform = mirrored
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: CVPixelBufferCreationAttributes(
            pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA), size: CVImageSize(width: 960, height: 540)
        ))
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        try reader.start()
        let context = CIContext(options: [.cacheIntermediates: false])
        let pool = try #require(receiver.pixelBufferPool)
        var frame = 0
        while let ready = try await provider.next() {
            let image = ready.withUnsafeSampleBuffer { sample in sample.imageBuffer.map { CIImage(cvPixelBuffer: $0) } }
            guard let image else { continue }
            // Upright as the take shows it, made 540 wide, then stored transposed: .leftMirrored turns it back.
            var upright = image.oriented(recording.orientation)
            upright = upright.transformed(by: CGAffineTransform(scaleX: 540 / upright.extent.width, y: 960 / upright.extent.height))
            upright = upright.transformed(by: CGAffineTransform(translationX: -upright.extent.minX, y: -upright.extent.minY))
            var stored = upright.oriented(.leftMirrored)
            stored = stored.transformed(by: CGAffineTransform(translationX: -stored.extent.minX, y: -stored.extent.minY))
            let buffer = try pool.makeMutablePixelBuffer()
            buffer.withUnsafeBuffer { context.render(stored, to: $0) }
            try await receiver.append(CVReadOnlyPixelBuffer(buffer), with: CMTime(value: CMTimeValue(frame), timescale: 30))
            frame += 1
        }
        receiver.finish()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        await writer.finishWriting()
        #expect(writer.status == .completed && frame > 60)
        return url
    }

    @Test func theGateFindsTheFaceInAMirroredRecording() async throws {
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        guard let take = try await JoinLabMedia.withFace(takes, shortest: 8).first else {
            try Test.cancel("No take with a face on this iPhone: not validated")
        }
        let copy = try await mirroredCopy(of: take.url, from: take.duration / 2 - 1.5)
        defer { try? FileManager.default.removeItem(at: copy) }
        let recording = try #require(await JoinFrameReader.recording(at: copy))
        #expect(recording.orientation == .leftMirrored)
        #expect(recording.width == 960 && recording.height == 540)
        // Vision sees the face once it is told how the frames turn upright.
        let faces = await JoinFrameReader.read(copy, at: [0.5, 1.5, 2.5]) { buffer in
            (turned: JoinFrameReader.face(in: buffer, orientation: recording.orientation), asStored: JoinFrameReader.face(in: buffer, orientation: .up))
        }
        let turned = faces.compactMap { $0?.turned }
        print("JOIN MIRRORED faces turned upright \(turned.count) of 3, read as stored \(faces.compactMap { $0?.asStored }.count) of 3")
        #expect(turned.count == 3)
        // The gate reaches the picture: a pause cut out of the copy is judged on its face, not refused for want of one.
        var edit = TakeEdit(sourceDuration: 3, aspect: .portrait)
        var pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 1.3, end: 1.5), confidence: 0.95, status: .removed)
        _ = edit.timeline.remove([pause])
        pause.span = TimeSpan(start: 1, end: 1.8)
        pause.removedSpan = TimeSpan(start: 1.3, end: 1.5)
        edit.suggestions = [pause]
        let plan = RenderPlan(edit, purpose: .export(burnsInCaptions: false, shortSide: 1080, frameRate: 30))
        let refusals = await MorphCutMaker(answers: JoinAnswers()).refusals(for: plan, take: copy, frameRate: 30, shortSide: 1080)
        print("JOIN MIRRORED the gate: \(refusals.map { $0 ?? "morph" })")
        #expect(refusals.count == 1)
        #expect(!refusals.contains { $0 == "no face" || $0 == "frames not read" || $0 == "no flow" })
    }
}
#endif
