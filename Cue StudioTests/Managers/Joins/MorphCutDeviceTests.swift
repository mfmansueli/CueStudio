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
    private func frame(
        _ take: URL, at time: TimeInterval, orientation: CGImagePropertyOrientation, width: Int = MorphCutDeviceTests.width
    ) async throws -> CVPixelBuffer {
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
        let catalog = JoinLabMedia.catalog()
        var lines: [String] = []
        var results: [String: [(ssim: Double, sharp: Double, motion: Double, bad: Double)]] = [:]
        var sheet: [[CIImage]] = []
        let began = ContinuousClock.now
        for (takeIndex, take) in takes.enumerated() {
            if ContinuousClock.now - began > .seconds(200) { break }
            let orientation = try await JoinLabMedia.orientation(of: take)
            let duration = try await AVURLAsset(url: take).load(.duration).seconds
            let probe = try await frame(take, at: 0.5, orientation: orientation)
            let renderer = try MorphCutRenderer(width: CVPixelBufferGetWidth(probe), height: CVPixelBufferGetHeight(probe))
            let spots = stride(from: 2.0, to: duration - 2, by: max(1, (duration - 4) / 4)).prefix(4)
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
                        "\(catalog[takeIndex].label) at \(String(format: "%.1f", start)) gap \(gap) s",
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

    // MARK: - Real joins

    /// A join: the last frame kept before it and the first after it, in one take or two.
    private struct Join {
        var name: String
        var take: Int
        var end: TimeInterval
        var other: Int
        var start: TimeInterval
    }

    private struct Sound {
        var samples: [Float]
        var rate: Double
        var pauses: [TimeSpan]
        var speech: TimeSpan
    }

    private func sound(_ take: URL) async throws -> Sound {
        let read = try await JoinLabMedia.samples(of: take)
        let levels = JoinLabMedia.levels(read.samples, rate: read.rate)
        let limit = PauseFinder.threshold(of: levels)
        let first = Double(levels.firstIndex { $0 >= limit } ?? 0) * PauseFinder.interval
        let last = Double((levels.lastIndex { $0 >= limit } ?? levels.count - 1) + 1) * PauseFinder.interval
        return Sound(samples: read.samples, rate: read.rate, pauses: PauseFinder.pauses(levels: levels), speech: TimeSpan(start: first, end: last))
    }

    private func slice(_ sound: Sound, _ from: TimeInterval, _ to: TimeInterval) -> [Float] {
        let start = max(0, Int(from * sound.rate)), end = min(sound.samples.count, Int(to * sound.rate))
        return start < end ? Array(sound.samples[start..<end]) : []
    }

    /// Every pause cut as today (0.12 s kept each side) and every pair of takes a creator joins (`JoinLabMedia.pairs`: the end of
    /// one's speech to the start of the other's).
    private func joins(_ sounds: [Sound], catalog: [JoinLabMedia.Entry]) -> [Join] {
        var list: [Join] = []
        for (index, sound) in sounds.enumerated() {
            for (number, pause) in sound.pauses.enumerated() {
                list.append(Join(
                    name: "\(catalog[index].label) pause \(number)", take: index, end: pause.start + 0.12, other: index, start: pause.end - 0.12
                ))
            }
        }
        for pair in JoinLabMedia.pairs(catalog) where pair.from < sounds.count && pair.to < sounds.count {
            list.append(Join(
                name: "\(catalog[pair.from].label) → \(catalog[pair.to].label)", take: pair.from, end: sounds[pair.from].speech.end + 0.12,
                other: pair.to, start: max(0, sounds[pair.to].speech.start - 0.12)
            ))
        }
        return list
    }

    @Test(arguments: ["within", "between"])
    func morphAcrossRealJoins(kind: String) async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("morph-\(kind)")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        let catalog = JoinLabMedia.catalog()
        let began = ContinuousClock.now
        var orientations: [CGImagePropertyOrientation] = []
        var sounds: [Sound] = []
        for take in takes {
            orientations.append(try await JoinLabMedia.orientation(of: take))
            sounds.append(try await sound(take))
        }
        var lines: [String] = []
        var sheet: [[CIImage]] = []
        var verdicts: [MorphCutGate.Verdict] = []
        log("\(kind) · takes read in \(Int((ContinuousClock.now - began) / .seconds(1))) s", into: &lines)
        for join in joins(sounds, catalog: catalog) where (join.take == join.other) == (kind == "within") {
            // Each test has 5 minutes: what's left waits for another run.
            if ContinuousClock.now - began > .seconds(230) {
                log("stopped for time", into: &lines)
                break
            }
            let stage = ContinuousClock.now
            let a = try await frame(takes[join.take], at: join.end, orientation: orientations[join.take])
            let b = try await frame(takes[join.other], at: join.start, orientation: orientations[join.other])
            guard let faceA = frames.face(in: a), let faceB = frames.face(in: b) else {
                log("\(join.name) · no face", into: &lines)
                continue
            }
            let read = (ContinuousClock.now - stage) / .milliseconds(1)
            let renderer = try MorphCutRenderer(width: CVPixelBufferGetWidth(a), height: CVPixelBufferGetHeight(a))
            let region = JoinLabFrames.square(around: faceA.box.union(faceB.box), margin: 0.2)
            let union = faceA.box.union(faceB.box)
            let flowStarted = ContinuousClock.now
            let flow = try await renderer.flow(from: a, to: b, face: CGRect(x: union.minX, y: 1 - union.maxY, width: union.width, height: union.height))
            let flowTime = (ContinuousClock.now - flowStarted) / .milliseconds(1)
            let shift = faceA.shift(to: faceB)
            let planeA = frames.facePlane(a, region: region), planeB = frames.facePlane(b, region: region)
            var parts = [
                join.name,
                String(
                    format: "face move %.2f widths scale %.2f turn %.2f rad mouth %.2f→%.2f · flow face %.1f px bg %.1f px unexplained face %.0f%% all %.0f%% · hard cut ssim %.3f",
                    shift.move, shift.scale, faceA.turn(to: faceB), faceA.mouth, faceB.mouth, flow.faceMotion, flow.backgroundMotion,
                    flow.faceInconsistency * 100, flow.inconsistency * 100, planeA.ssim(planeB)
                ),
                String(format: "read %.0f ms flow %.0f ms", read, flowTime),
            ]
            let gate = MorphCutGate.verdict(
                faceUnexplained: flow.faceInconsistency, pictureUnexplained: flow.inconsistency, move: shift.move, turn: faceA.turn(to: faceB)
            )
            verdicts.append(gate.0)
            parts.append("gate \(gate.0.rawValue)" + (gate.1.map { " (\($0))" } ?? ""))
            for (method, count) in [(MorphCutRenderer.Method.frameRateConversion, 6), (.lowLatency, 7)] {
                let started = ContinuousClock.now
                guard let sequence = try? await renderer.frames(between: a, and: b, count: count, method: method) else {
                    parts.append("\(method.rawValue) failed")
                    continue
                }
                let milliseconds = (ContinuousClock.now - started) / .milliseconds(1)
                let planes = [planeA] + sequence.map { frames.facePlane($0, region: region) } + [planeB]
                let steps = zip(planes, planes.dropFirst()).map { 1 - $0.ssim($1) }
                let middle = planes[planes.count / 2]
                let sharp = middle.sharpness / max(1e-9, (planeA.sharpness + planeB.sharpness) / 2)
                let ghost = middle.ssim(planeA.blended(with: planeB))
                parts.append(String(
                    format: "%@ %d frames %.0f ms · largest step %.3f (hard cut %.3f) · middle sharpness %.2f · middle like a dissolve %.3f",
                    method.rawValue, count, milliseconds, steps.max() ?? 0, 1 - planeA.ssim(planeB), sharp, ghost
                ))
                if sheet.count < 24 { sheet.append(([a] + sequence + [b]).map { frames.crop($0, region: region, size: 120) }) }
            }
            log(parts.joined(separator: " · "), into: &lines)
        }
        log("SUMMARY \(kind) · joins with a face \(verdicts.count) · morph \(verdicts.filter { $0 == .morph }.count)", into: &lines)
        try frames.writeSheet(sheet, tile: 120, to: folder.appending(path: "\(kind)-sheet.jpg"))
        try lines.joined(separator: "\n").write(to: folder.appending(path: "\(kind).txt"), atomically: true, encoding: .utf8)
    }

    /// Before (today's cut) and after (the frames made, the room's tone under them) for the first joins of each kind.
    @Test func morphClips() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("morph-clips")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        let catalog = JoinLabMedia.catalog()
        var orientations: [CGImagePropertyOrientation] = []
        var sounds: [Sound] = []
        for take in takes {
            orientations.append(try await JoinLabMedia.orientation(of: take))
            sounds.append(try await sound(take))
        }
        // Two within a take the gate passes and one it sends to a plain cut; one of each between takes. Each clip pair: today's
        // cut and the morph (written for the failing ones too, to see why they fail).
        var wanted: [String: Int] = ["within morph": 2, "within plainCut": 1, "between morph": 1, "between plainCut": 1]
        var lines: [String] = []
        let began = ContinuousClock.now
        for join in joins(sounds, catalog: catalog) {
            if ContinuousClock.now - began > .seconds(200) || wanted.values.allSatisfy({ $0 == 0 }) { break }
            let a = try await frame(takes[join.take], at: join.end, orientation: orientations[join.take])
            let b = try await frame(takes[join.other], at: join.start, orientation: orientations[join.other])
            guard let faceA = frames.face(in: a), let faceB = frames.face(in: b) else { continue }
            let renderer = try MorphCutRenderer(width: CVPixelBufferGetWidth(a), height: CVPixelBufferGetHeight(a))
            let union = faceA.box.union(faceB.box)
            let flow = try await renderer.flow(from: a, to: b, face: CGRect(x: union.minX, y: 1 - union.maxY, width: union.width, height: union.height))
            let gate = MorphCutGate.verdict(
                faceUnexplained: flow.faceInconsistency, pictureUnexplained: flow.inconsistency, move: faceA.shift(to: faceB).move,
                turn: faceA.turn(to: faceB)
            )
            let key = (join.take == join.other ? "within " : "between ") + gate.0.rawValue
            guard let left = wanted[key], left > 0 else { continue }
            wanted[key] = left - 1
            let made = try await renderer.frames(between: a, and: b, count: 6, method: .frameRateConversion)
            let prefix = key.replacingOccurrences(of: " ", with: "-") + "-\(left)"
            try await writeClips(prefix, join: join, takes: takes, orientations: orientations, sounds: sounds, made: made, folder: folder)
            log("\(prefix): \(join.name)" + (gate.1.map { " · \($0)" } ?? ""), into: &lines)
        }
        try lines.joined(separator: "\n").write(to: folder.appending(path: "clips.txt"), atomically: true, encoding: .utf8)
    }

    private func writeClips(
        _ prefix: String, join: Join, takes: [URL], orientations: [CGImagePropertyOrientation], sounds: [Sound], made: [CVPixelBuffer],
        folder: URL
    ) async throws {
        let one = sounds[join.take], two = sounds[join.other]
        let before = try await JoinLabMedia.frames(of: takes[join.take], from: max(0, join.end - 1.5), to: join.end)
            .map { try frames.upright($0.buffer, orientation: orientations[join.take], width: 720) }
        let after = try await JoinLabMedia.frames(of: takes[join.other], from: join.start, to: join.start + 1.5)
            .map { try frames.upright($0.buffer, orientation: orientations[join.other], width: 720) }
        let a = slice(one, join.end - Double(before.count) / 30, join.end)
        let b = slice(two, join.start, join.start + Double(after.count) / 30)
        let fade = Int(RoomTone.fade * one.rate)
        try await JoinClipWriter.write(
            frames: before + after, sound: RoomTone.dipped(a, b, fade: Int(EditedComposition.cutFade * one.rate)), rate: one.rate,
            to: folder.appending(path: "\(prefix)-today.mp4"), context: frames.context
        )
        let gap = Int(Double(made.count) / 30 * one.rate)
        let longest = { (sound: Sound) -> [Float] in
            guard let pause = sound.pauses.max(by: { $0.duration < $1.duration }) else { return [] }
            return self.slice(sound, pause.start + 0.05, pause.end - 0.05)
        }
        let toneA = RoomTone.make(from: longest(one), count: gap + 2 * fade, rate: one.rate)
        let toneB = RoomTone.make(from: longest(two), count: gap + 2 * fade, rate: two.rate, seed: 2)
        try await JoinClipWriter.write(
            frames: before + made + after, sound: RoomTone.join(a, b, toneA: toneA, toneB: toneB, gap: gap, fade: fade), rate: one.rate,
            to: folder.appending(path: "\(prefix)-morph.mp4"), context: frames.context
        )
    }

    // MARK: - Cost

    @Test func whatAJoinCosts() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("morph-cost")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        let take = try #require(takes.first)
        let orientation = try await JoinLabMedia.orientation(of: take)
        var lines: [String] = []
        log("Takes are 1080p (owner, 17/12): the 2160×3840 rows scale this take up, so they measure time and memory only, never real 4K quality", into: &lines)
        for (width, height) in [(1080, 1920), (2160, 3840)] {
            let a = try await frame(take, at: 3, orientation: orientation, width: width)
            let b = try await frame(take, at: 3.6, orientation: orientation, width: width)
            let renderer = try MorphCutRenderer(width: CVPixelBufferGetWidth(a), height: CVPixelBufferGetHeight(a))
            let runs: [(MorphCutRenderer.Method, Int)] = [
                (.frameRateConversion, 4), (.frameRateConversion, 6), (.frameRateConversion, 10), (.lowLatency, 3), (.lowLatency, 7),
            ]
            for (method, count) in runs {
                let memory = MotionAnalysisDeviceTests.footprint()
                var times: [Double] = []
                var failure: String?
                for _ in 0..<4 {
                    let started = ContinuousClock.now
                    do {
                        _ = try await renderer.frames(between: a, and: b, count: count, method: method)
                    } catch {
                        failure = "\(error)"
                        break
                    }
                    times.append((ContinuousClock.now - started) / .milliseconds(1))
                }
                let grown = Double(MotionAnalysisDeviceTests.footprint() - memory) / 1_048_576
                let line: String
                if let failure {
                    line = "\(width)×\(height) \(method.rawValue) \(count) frames failed: \(failure)"
                } else {
                    let warm = times.dropFirst().sorted()
                    line = String(
                        format: "%d×%d %@ %d frames · first %.0f ms (model load) · then median %.0f ms · memory +%.0f MB · thermal %@",
                        width, height, method.rawValue, count, times.first ?? 0, warm[warm.count / 2], grown,
                        MotionAnalysisDeviceTests.name(ProcessInfo.processInfo.thermalState)
                    )
                }
                log(line, into: &lines)
            }
            if width > 1080 {
                // 4K: the frame processors refuse it (17/12), so the frames are made at 1080p and scaled back up.
                let started = ContinuousClock.now
                let smallA = try frames.upright(a, orientation: .up, width: 1080), smallB = try frames.upright(b, orientation: .up, width: 1080)
                let small = try MorphCutRenderer(width: CVPixelBufferGetWidth(smallA), height: CVPixelBufferGetHeight(smallA))
                let made = try await small.frames(between: smallA, and: smallB, count: 6, method: .frameRateConversion)
                let upscaled = try made.map { try frames.upright($0, orientation: .up, width: width) }
                log(String(
                    format: "%d×%d through 1080p: frameRateConversion 6 frames, scaled down and up, %.0f ms (%d frames)", width, height,
                    (ContinuousClock.now - started) / .milliseconds(1), upscaled.count
                ), into: &lines)
            }
            let started = ContinuousClock.now
            _ = try? await renderer.flow(from: a, to: b, face: CGRect(x: 0.3, y: 0.2, width: 0.4, height: 0.3))
            log(String(format: "%d×%d optical flow %.0f ms", width, height, (ContinuousClock.now - started) / .milliseconds(1)), into: &lines)
        }
        try lines.joined(separator: "\n").write(to: folder.appending(path: "cost.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
