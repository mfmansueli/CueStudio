//
//  MorphCutDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import Cue_Studio

#if !targetEnvironment(simulator)
/// Morph cut on this iPhone, on links to its takes (only read): VideoToolbox's frame processors make the frames between the last
/// frame before a cut and the first after it. Measured against real frames (two frames of a take a gap apart, the in-between
/// made and compared with the frame really there), across the pauses a join cuts, and between takes: how alike (SSIM of the
/// face), how sharp, how far the optical flow says things move and where it can't explain them, and what it costs. Sheets and
/// numbers in `Documents/JoinLab/morph`; printed as `JOIN MORPH …` (never what is said).
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device MorphCutDeviceTests`.
@MainActor
@Suite(
    "Join lab: morph cut",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(5))
)
struct MorphCutDeviceTests {
    /// The width the lab works at (upright portrait 1080 × 1920).
    static let width = 1080
    private let frames = JoinLabFrames()

    /// One frame of `take` upright at `width` (the first at or after `time`).
    private func frame(_ take: URL, at time: TimeInterval, orientation: CGImagePropertyOrientation, width: Int = MorphCutDeviceTests.width) async throws -> CVPixelBuffer {
        let read = try await JoinLabMedia.frames(of: take, from: time, to: time + 0.05)
        let first = try #require(read.first, "No frame at \(time)")
        return try frames.upright(first.buffer, orientation: orientation, width: width)
    }

    /// What one in-between frame looks like against what it should: SSIM of the face with the real frame and its sharpness
    /// against the frames it came from.
    private func judge(_ made: CVPixelBuffer, truth: CVPixelBuffer, a: CVPixelBuffer, b: CVPixelBuffer, region: CGRect) -> (ssim: Double, sharp: Double) {
        let plane = frames.facePlane(made, region: region)
        let sharpness = (frames.facePlane(a, region: region).sharpness + frames.facePlane(b, region: region).sharpness) / 2
        return (plane.ssim(frames.facePlane(truth, region: region)), plane.sharpness / max(1e-9, sharpness))
    }

    private func log(_ line: String, into lines: inout [String]) {
        print("JOIN MORPH \(line)")
        lines.append(line)
    }

    /// Two frames a gap apart in a take, the one between them made by each method and compared with the real one.
    @Test func inBetweensAgainstRealFrames() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("morph-truth")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        var lines: [String] = []
        var results: [String: [(ssim: Double, sharp: Double, motion: Double, bad: Double)]] = [:]
        var sheet: [[CIImage]] = []
        for (takeIndex, take) in takes.enumerated() {
            let orientation = try await JoinLabMedia.orientation(of: take)
            let duration = try await AVURLAsset(url: take).load(.duration).seconds
            let probe = try await frame(take, at: 0.5, orientation: orientation)
            let renderer = try MorphCutRenderer(width: CVPixelBufferGetWidth(probe), height: CVPixelBufferGetHeight(probe))
            let spots = stride(from: 2.0, to: duration - 2, by: max(1, (duration - 4) / 6)).prefix(6)
            for start in spots {
                for gap in [0.1, 0.5, 1.0] {
                    let a = try await frame(take, at: start, orientation: orientation)
                    let truth = try await frame(take, at: start + gap / 2, orientation: orientation)
                    let b = try await frame(take, at: start + gap, orientation: orientation)
                    guard let face = frames.face(in: truth) else { continue }
                    let region = JoinLabFrames.square(around: face.box)
                    let flipped = CGRect(x: face.box.minX, y: 1 - face.box.maxY, width: face.box.width, height: face.box.height)
                    let flow = try await renderer.flow(from: a, to: b, face: flipped)
                    var row: [CIImage] = [frames.crop(a, region: region, size: 128), frames.crop(truth, region: region, size: 128)]
                    var parts = [
                        "take \(takeIndex) at \(String(format: "%.1f", start)) gap \(gap) s",
                        String(
                            format: "flow face %.1f px bg %.1f px · unexplained face %.0f%% all %.0f%%",
                            flow.faceMotion, flow.backgroundMotion, flow.faceInconsistency * 100, flow.inconsistency * 100
                        ),
                    ]
                    for method in MorphCutRenderer.Method.allCases {
                        let started = ContinuousClock.now
                        guard let made = try? await renderer.frames(between: a, and: b, count: 1, method: method).first else {
                            parts.append("\(method.rawValue) failed")
                            continue
                        }
                        let milliseconds = (ContinuousClock.now - started) / .milliseconds(1)
                        let judged = judge(made, truth: truth, a: a, b: b, region: region)
                        results["\(method.rawValue) \(gap)", default: []].append((judged.ssim, judged.sharp, flow.faceMotion, flow.faceInconsistency))
                        parts.append(String(format: "%@ ssim %.3f sharp %.2f %.0f ms", method.rawValue, judged.ssim, judged.sharp, milliseconds))
                        row.append(frames.crop(made, region: region, size: 128))
                    }
                    // A dissolve's middle and holding the first frame: what a morph has to beat.
                    let truthPlane = frames.facePlane(truth, region: region)
                    let aPlane = frames.facePlane(a, region: region), bPlane = frames.facePlane(b, region: region)
                    let blend = aPlane.blended(with: bPlane)
                    let blendSharp = blend.sharpness / max(1e-9, (aPlane.sharpness + bPlane.sharpness) / 2)
                    results["dissolve \(gap)", default: []].append((blend.ssim(truthPlane), blendSharp, flow.faceMotion, flow.faceInconsistency))
                    results["hold \(gap)", default: []].append((aPlane.ssim(truthPlane), 1, flow.faceMotion, flow.faceInconsistency))
                    parts.append(String(format: "dissolve ssim %.3f · hold ssim %.3f", blend.ssim(truthPlane), aPlane.ssim(truthPlane)))
                    row.append(frames.crop(b, region: region, size: 128))
                    if sheet.count < 18 { sheet.append(row) }
                    log(parts.joined(separator: " · "), into: &lines)
                }
            }
        }
        for key in results.keys.sorted() {
            let values = results[key] ?? []
            let ssim = values.map { $0.ssim }.sorted(), sharp = values.map { $0.sharp }.sorted()
            log(String(format: "SUMMARY %@ n %d · ssim median %.3f worst %.3f · sharpness median %.2f worst %.2f",
                       key, values.count, ssim[ssim.count / 2], ssim.first ?? 0, sharp[sharp.count / 2], sharp.first ?? 0), into: &lines)
        }
        try frames.writeSheet(sheet, tile: 128, to: folder.appending(path: "truth-sheet.jpg"))
        try lines.joined(separator: "\n").write(to: folder.appending(path: "truth.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
