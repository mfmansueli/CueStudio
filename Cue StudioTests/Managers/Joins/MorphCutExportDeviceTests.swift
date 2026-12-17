//
//  MorphCutExportDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

#if !targetEnvironment(simulator)
/// What the export's joins cost on this iPhone (`PauseCutPicker`, `MorphCutMaker`, `RoomToneTrack`): a 30 s 1080p export of a link to
/// one of its takes (only read; the lab's case 1 when it is there, else the newest of 34 s or more) with 10 and with 40 pauses cut
/// out, exported plain (as 1.0.2) and with the joins, timed. The pauses are set evenly (0.6 s heard, 0.1 s cut), so the gate judges
/// whatever the face does there. Printed as `JOIN EXPORT …` and in `Documents/JoinLab/morph-export/export.txt`.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device MorphCutExportDeviceTests`.
@MainActor
@Suite(
    "Join lab: export with morph cuts",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(5))
)
struct MorphCutExportDeviceTests {
    /// The take's first 30 s of video with `cuts` pauses cut out evenly.
    private func edit(duration: TimeInterval, cuts: Int) -> TakeEdit {
        var edit = TakeEdit(sourceDuration: duration, aspect: .portrait)
        edit.voiceEnhancement = .off
        let length = 30 + Double(cuts) * 0.1
        // Each cut out (0.1 s) first, then heard as the 0.6 s around it.
        var pauses = (1...cuts).map { number in
            let middle = length * Double(number) / Double(cuts + 1)
            return CleanUpSuggestion(kind: .pause, span: TimeSpan(start: middle - 0.05, end: middle + 0.05), confidence: 0.9, status: .removed)
        }
        _ = edit.timeline.remove(pauses)
        for index in pauses.indices {
            let cut = pauses[index].span
            pauses[index].removedSpan = cut
            pauses[index].span = TimeSpan(start: cut.start - 0.25, end: cut.end + 0.25)
        }
        edit.suggestions = pauses
        if let last = edit.timeline.segments.last {
            _ = edit.timeline.trimSegment(id: last.id, edge: .end, toSource: length)
        }
        return edit
    }

    private func export(_ take: URL, edit: TakeEdit, joins: Bool) async throws -> (seconds: Double, length: Double) {
        let service = joins
            ? VideoExportService(sounds: RecordingSoundCache())
            : VideoExportService(sounds: RecordingSoundCache(), morphCuts: nil, cutPicker: nil)
        let started = ContinuousClock.now
        let output = try await service.export(
            videoAt: take, options: ExportOptions(aspect: .portrait, edit: edit, shortSide: 1080, frameRate: 30)
        )
        let seconds = (ContinuousClock.now - started) / .seconds(1)
        defer { try? FileManager.default.removeItem(at: output) }
        return (seconds, try await AVURLAsset(url: output).load(.duration).seconds)
    }

    @Test func thirtySecondsWithTenAndFortyCuts() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("morph-export")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        let catalog = JoinLabMedia.catalog()
        var chosen: (url: URL, duration: Double)?
        let preferred = catalog.indices.filter { catalog[$0].labCase == 1 } + Array(takes.indices)
        for index in preferred where index < takes.count && chosen == nil {
            let duration = try await AVURLAsset(url: takes[index]).load(.duration).seconds
            if duration >= 34 { chosen = (takes[index], duration) }
        }
        guard let take = chosen else {
            Issue.record("No take of 34 s or more on this iPhone: not validated")
            return
        }
        var lines: [String] = []
        func log(_ line: String) {
            print("JOIN EXPORT \(line)")
            lines.append(line)
        }
        for cuts in [10, 40] {
            let edit = edit(duration: take.duration, cuts: cuts)
            let plan = RenderPlan(edit, purpose: .export(burnsInCaptions: false, shortSide: 1080, frameRate: 30))
            let candidates = MorphCutPlan.joins(in: edit, frameRate: 30) { _ in 1080 }.count
            let morphs = await MorphCutMaker().morphs(for: plan, take: take.url, frameRate: 30, shortSide: 1080)
            let plain = try await export(take.url, edit: edit, joins: false)
            let joined = try await export(take.url, edit: edit, joins: true)
            log(String(
                format: "%d cuts (%d may morph, %d passed the gate): plain %.1f s, with the joins %.1f s (+%.1f s); length %.2f s and %.2f s",
                cuts, candidates, morphs?.joins.count ?? 0, plain.seconds, joined.seconds, joined.seconds - plain.seconds,
                plain.length, joined.length
            ))
            #expect(abs(plain.length - joined.length) < 0.05)
        }
        log("thermal \(MotionAnalysisDeviceTests.name(ProcessInfo.processInfo.thermalState))")
        try lines.joined(separator: "\n").write(to: folder.appending(path: "export.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
