//
//  CutFrameDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import Cue_Studio

/// Choosing the frames a join cuts at inside a pause, on this iPhone's takes (links, only read): every frame near both edges of
/// each pause gets its face from Vision, and `CutFramePicker` picks the pair most alike with open eyes. Compared with today's
/// cut (0.12 s of the pause kept on each side, `SilenceDetector.padding`): how far the face jumps, how alike the face looks
/// (SSIM), how many cuts land on a blink. Sheets and numbers in `Documents/JoinLab/cut-frames`; printed as `JOIN CUT …`.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device CutFrameDeviceTests`.
@MainActor
@Suite(
    "Join lab: the cut's frames",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(5))
)
struct CutFrameDeviceTests {
    private let frames = JoinLabFrames()
    /// Today's cut keeps this much of the pause on each side.
    private let padding = 0.12
    /// How far into the pause from each edge the picker looks.
    private let reach = 0.45

    private struct Seen {
        var time: TimeInterval
        var buffer: CVPixelBuffer
        var face: JoinFace?
    }

    private func seen(_ take: URL, from: TimeInterval, to: TimeInterval, orientation: CGImagePropertyOrientation) async throws -> [Seen] {
        try await JoinLabMedia.frames(of: take, from: from, to: to).map { frame in
            let upright = try frames.upright(frame.buffer, orientation: orientation, width: 540)
            return Seen(time: frame.time, buffer: upright, face: frames.face(in: upright))
        }
    }

    private func nearest(_ list: [Seen], to time: TimeInterval) -> Int? {
        list.indices.min { abs(list[$0].time - time) < abs(list[$1].time - time) }
    }

    // One test per hard case the owner recorded ("1 · Cabeça parada" … "7 · Em 3 partes"), each with its own 5 minutes.
    @Test func case1() async throws { try await pickedFramesAgainstTodaysCut(case: 1) }
    @Test func case2() async throws { try await pickedFramesAgainstTodaysCut(case: 2) }
    @Test func case3() async throws { try await pickedFramesAgainstTodaysCut(case: 3) }
    @Test func case4() async throws { try await pickedFramesAgainstTodaysCut(case: 4) }
    @Test func case5() async throws { try await pickedFramesAgainstTodaysCut(case: 5) }
    @Test func case6() async throws { try await pickedFramesAgainstTodaysCut(case: 6) }
    @Test func case7() async throws { try await pickedFramesAgainstTodaysCut(case: 7) }

    private func pickedFramesAgainstTodaysCut(case number: Int) async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("cut-case\(number)")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        let catalog = JoinLabMedia.catalog()
        var lines: [String] = []
        var sheet: [[CIImage]] = []
        var today: [(distance: Double, ssim: Double, blink: Bool)] = []
        var picked: [(distance: Double, ssim: Double, blink: Bool)] = []
        var keptChange: [Double] = []
        let began = ContinuousClock.now
        for takeIndex in JoinLabMedia.indices(ofCase: number, in: catalog) {
            // Each test has 5 minutes: the takes left wait for another run.
            if ContinuousClock.now - began > .seconds(200) { break }
            let take = takes[takeIndex]
            let orientation = try await JoinLabMedia.orientation(of: take)
            let sound = try await JoinLabMedia.samples(of: take)
            let pauses = PauseFinder.pauses(levels: JoinLabMedia.levels(sound.samples, rate: sound.rate)).filter { $0.duration >= 0.4 }
            var windows: [(pause: TimeSpan, ends: [Seen], starts: [Seen])] = []
            for pause in pauses.prefix(8) {
                let depth = min(reach, pause.duration / 2)
                let ends = try await seen(take, from: pause.start + 0.03, to: pause.start + depth, orientation: orientation)
                let starts = try await seen(take, from: pause.end - depth, to: pause.end - 0.03, orientation: orientation)
                windows.append((pause, ends, starts))
            }
            let usual = CutFramePicker.usualEyes(windows.flatMap { $0.ends + $0.starts }.compactMap(\.face))
            for (pause, ends, starts) in windows {
                guard let todayEnd = nearest(ends, to: pause.start + padding), let todayStart = nearest(starts, to: pause.end - padding),
                      let choice = CutFramePicker.pick(
                          ends: ends.map { .init(time: $0.time, face: $0.face) }, starts: starts.map { .init(time: $0.time, face: $0.face) },
                          usualEyes: usual, pause: pause
                      ) else { continue }
                func judge(_ a: Seen, _ b: Seen) -> (distance: Double, ssim: Double, blink: Bool)? {
                    guard let faceA = a.face, let faceB = b.face else { return nil }
                    let region = JoinLabFrames.square(around: faceA.box.union(faceB.box), margin: 0.15)
                    let ssim = frames.facePlane(a.buffer, region: region).ssim(frames.facePlane(b.buffer, region: region))
                    let blink = CutFramePicker.blinks(faceA, usualEyes: usual) || CutFramePicker.blinks(faceB, usualEyes: usual)
                    return (faceA.distance(to: faceB), ssim, blink)
                }
                guard let before = judge(ends[todayEnd], starts[todayStart]), let after = judge(ends[choice.end], starts[choice.start]) else { continue }
                today.append(before)
                picked.append(after)
                let keptBefore = (ends[todayEnd].time - pause.start) + (pause.end - starts[todayStart].time)
                let keptAfter = (ends[choice.end].time - pause.start) + (pause.end - starts[choice.start].time)
                keptChange.append(keptAfter - keptBefore)
                let line = String(
                    format: "%@ pause %.2f s · today distance %.3f ssim %.3f blink %@ · picked distance %.3f ssim %.3f blink %@ · kept %.2f → %.2f s",
                    catalog[takeIndex].label, pause.duration, before.distance, before.ssim, before.blink ? "yes" : "no", after.distance, after.ssim,
                    after.blink ? "yes" : "no", keptBefore, keptAfter
                )
                print("JOIN CUT \(line)")
                lines.append(line)
                if sheet.count < 24, let faceA = ends[todayEnd].face {
                    let region = JoinLabFrames.square(around: faceA.box)
                    sheet.append([ends[todayEnd], starts[todayStart], ends[choice.end], starts[choice.start]].map {
                        frames.crop($0.buffer, region: region, size: 160)
                    })
                }
            }
        }
        func median(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }
        let better = zip(today, picked).filter { $1.distance < $0.distance - 0.01 }.count
        let summary = String(
            format: "SUMMARY case %d n %d · distance median today %.3f picked %.3f (better in %d) · ssim median today %.3f picked %.3f"
                + " · blinks today %d picked %d · kept pause change median %.2f s",
            number, today.count, median(today.map { $0.distance }), median(picked.map { $0.distance }), better, median(today.map { $0.ssim }),
            median(picked.map { $0.ssim }), today.filter { $0.blink }.count, picked.filter { $0.blink }.count, median(keptChange)
        )
        print("JOIN CUT \(summary)")
        lines.append(summary)
        try frames.writeSheet(sheet, tile: 160, to: folder.appending(path: "cut-sheet.jpg"))
        try lines.joined(separator: "\n").write(to: folder.appending(path: "cut-frames.txt"), atomically: true, encoding: .utf8)
    }
}
