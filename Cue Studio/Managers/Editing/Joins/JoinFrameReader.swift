//
//  JoinFrameReader.swift
//  Cue Studio
//

import AVFoundation
import CoreVideo
import Foundation
import ImageIO
import Vision

/// Reads the frames around a cut as the compositor gets them (32BGRA, as the recording stores them) and the face in each, for the
/// export's joins (`PauseCutPicker`, `MorphCutMaker`).
nonisolated enum JoinFrameReader {
    /// A recording a join plays: its file, its stored size and how its frames turn upright.
    struct Recording: Sendable {
        let url: URL
        let width: Int
        let height: Int
        let orientation: CGImagePropertyOrientation
    }

    static func recording(at url: URL) async -> Recording? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) else { return nil }
        return Recording(
            url: url, width: Int(size.width.rounded()), height: Int(size.height.rounded()),
            orientation: MorphCutPlan.orientation(of: transform)
        )
    }

    /// `body` run on the frame showing at each of `times` (seconds of the recording, in order), in one pass over the file;
    /// nil where the file has no frame for it. Each frame is let go once `body` has run, so a pass never holds the decoder's frames.
    static func read<Value>(_ url: URL, at times: [TimeInterval], _ body: (CVPixelBuffer) -> Value?) async -> [Value?] {
        var values = [Value?](repeating: nil, count: times.count)
        guard let first = times.min(), let last = times.max() else { return values }
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else {
            return values
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        output.alwaysCopiesSampleData = false
        let start = max(0, first - 0.5)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 6000), duration: CMTime(seconds: last + 0.1 - start, preferredTimescale: 6000)
        )
        guard reader.canAdd(output) else { return values }
        reader.add(output)
        guard reader.startReading() else { return values }
        defer { reader.cancelReading() }
        let order = times.indices.sorted { times[$0] < times[$1] }
        var next = 0
        var shown: CVPixelBuffer?
        while next < order.count, let sample = output.copyNextSampleBuffer() {
            guard let image = sample.imageBuffer else { continue }
            let time = sample.presentationTimeStamp.seconds
            // Every time asked for before this frame shows the frame before it.
            while next < order.count, time > times[order[next]] + 0.000_5 {
                if let shown { values[order[next]] = body(shown) }
                next += 1
            }
            shown = image
        }
        while next < order.count {
            if let shown { values[order[next]] = body(shown) }
            next += 1
        }
        return values
    }

    /// The face Vision finds in the upright picture (the largest), nil when none.
    static func face(in buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> JoinFace? {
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
}
