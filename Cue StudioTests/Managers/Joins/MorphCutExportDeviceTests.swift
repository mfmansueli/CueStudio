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
/// one of its takes with a face (only read; 34 s or more, else the longest played twice) with 10 and with 40 pauses cut out,
/// exported plain (as 1.0.2), with the cuts decided in the background first (`JoinPreparation`, as the editor does), and with
/// nothing decided ahead (the export decides `JoinChecks.exportCap` cuts itself), timed. The pauses are set evenly (0.6 s heard,
/// 0.1 s cut), so the gate judges whatever the face does there; then the take's real pauses (`PauseFinder`) are cut and what the
/// gate says of each is counted. Printed as `JOIN EXPORT …` and in
/// `Documents/JoinLab/morph-export/export.txt`.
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
    /// 30 s of the take's video with `cuts` pauses cut out evenly; with `copy` (the same take as a clip), 15 s of each, half the cuts
    /// in each.
    private func edit(duration: TimeInterval, cuts: Int, copy: ClipSource? = nil) -> TakeEdit {
        var edit = TakeEdit(sourceDuration: duration, aspect: .portrait)
        edit.voiceEnhancement = .off
        var recordings: [UUID?] = [nil]
        if let copy {
            edit.sources = [copy]
            edit.timeline.insertClip(source: copy.id, duration: copy.duration)
            recordings.append(copy.id)
        }
        let each = cuts / recordings.count
        let length = 30 / Double(recordings.count) + Double(each) * 0.1
        for recording in recordings {
            // Each cut out (0.1 s) first, then heard as the 0.6 s around it.
            var pauses = (1...each).map { number in
                let middle = length * Double(number) / Double(each + 1)
                var pause = CleanUpSuggestion(
                    kind: .pause, span: TimeSpan(start: middle - 0.05, end: middle + 0.05), confidence: 0.9, status: .removed
                )
                pause.sourceID = recording
                return pause
            }
            _ = edit.timeline.remove(pauses)
            for index in pauses.indices {
                let cut = pauses[index].span
                pauses[index].removedSpan = cut
                pauses[index].span = TimeSpan(start: cut.start - 0.25, end: cut.end + 0.25)
            }
            edit.suggestions += pauses
            if let last = edit.timeline.segments.last(where: { $0.sourceID == recording }) {
                _ = edit.timeline.trimSegment(id: last.id, edge: .end, toSource: length)
            }
        }
        return edit
    }

    private enum Joins { case plain, decided(JoinAnswers) }

    private func export(_ take: URL, edit: TakeEdit, joins: Joins) async throws -> (seconds: Double, length: Double) {
        let service = switch joins {
        case .plain: VideoExportService(sounds: RecordingSoundCache(), morphCuts: nil, cutPicker: nil)
        case .decided(let answers):
            VideoExportService(sounds: RecordingSoundCache(), morphCuts: MorphCutMaker(answers: answers), cutPicker: PauseCutPicker(answers: answers))
        }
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
        let preferred = catalog.indices.filter { catalog[$0].labCase == 1 } + Array(takes.indices)
        // A take of someone talking (a take of something else never morphs): 34 s or more, else the longest of 17 s or more, played
        // twice (itself, then as a clip).
        var withFace: [(url: URL, duration: Double)] = []
        for index in preferred where index < takes.count {
            let duration = try await AVURLAsset(url: takes[index]).load(.duration).seconds
            guard duration >= 17, let recording = await JoinFrameReader.recording(at: takes[index]) else { continue }
            let times = [0.3, 0.5, 0.7].map { $0 * duration }
            let faces = await JoinFrameReader.read(takes[index], at: times) { JoinFrameReader.face(in: $0, orientation: recording.orientation) }
            if faces.allSatisfy({ $0 != nil }) { withFace.append((takes[index], duration)) }
        }
        guard let take = withFace.first(where: { $0.duration >= 34 }) ?? withFace.max(by: { $0.duration < $1.duration }) else {
            try Test.cancel("No take of 17 s or more with a face on this iPhone: not validated")
        }
        var copy: ClipSource?
        if take.duration < 34 {
            let name = try EditMediaFiles.link(take.url)
            copy = ClipSource(fileName: name, duration: take.duration, title: "Again")
            copy?.id = UUID()
        }
        defer { if let copy { try? FileManager.default.removeItem(at: EditMediaFiles.url(for: copy.fileName)) } }
        var lines: [String] = []
        func log(_ line: String) {
            print("JOIN EXPORT \(line)")
            lines.append(line)
        }
        for cuts in [10, 40] {
            let edit = edit(duration: take.duration, cuts: cuts, copy: copy)
            let plain = try await export(take.url, edit: edit, joins: .plain)
            // Nothing decided ahead: the export decides a few cuts itself (`JoinChecks.exportCap`), the rest stay plain.
            let cold = try await export(take.url, edit: edit, joins: .decided(JoinAnswers()))
            // Decided in the background first, as the editor does once the edit settles: the export only draws.
            let answers = JoinAnswers()
            let started = ContinuousClock.now
            await JoinPreparation.prepare(edit, take: take.url, picker: PauseCutPicker(answers: answers), morphs: MorphCutMaker(answers: answers))
            let background = (ContinuousClock.now - started) / .seconds(1)
            let slid = PauseCutSlide.applying(
                await PauseCutPicker(answers: answers).slides(for: edit, take: take.url, frameRate: 30, cap: 0), to: edit
            )
            let plan = RenderPlan(slid, purpose: .export(burnsInCaptions: false, shortSide: 1080, frameRate: 30))
            let candidates = MorphCutPlan.joins(in: slid, frameRate: 30) { _ in 1080 }.count
            let morphs = await MorphCutMaker(answers: answers).morphs(for: plan, take: take.url, frameRate: 30, shortSide: 1080)
            for join in morphs?.joins ?? [] {
                #expect(morphs?.frame(at: CMTime(value: CMTimeValue(join.firstFrame), timescale: 30)) != nil, "the morph's frames are made")
            }
            let decided = try await export(take.url, edit: edit, joins: .decided(answers))
            log(String(
                format: "%d cuts (%d may morph, %d morph): plain %.1f s; decided in the background (%.1f s) %.1f s (%.2fx); "
                    + "nothing decided ahead %.1f s (%.2fx); length %.2f, %.2f and %.2f s",
                cuts, candidates, morphs?.joins.count ?? 0, plain.seconds, background, decided.seconds, decided.seconds / plain.seconds,
                cold.seconds, cold.seconds / plain.seconds, plain.length, decided.length, cold.length
            ))
            #expect(abs(plain.length - decided.length) < 0.05 && abs(plain.length - cold.length) < 0.05)
        }
        // The take's own pauses: what the gate says where the creator really stopped.
        let sound = try await JoinLabMedia.samples(of: take.url)
        let pauses = PauseFinder.pauses(levels: JoinLabMedia.levels(sound.samples, rate: sound.rate)).filter { $0.duration >= 0.4 }
        if !pauses.isEmpty {
            var real = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
            real.voiceEnhancement = .off
            // Each pause cut down to 0.3 s, as Clean up's punctuation rule leaves after a sentence.
            var cut = pauses.map { pause in
                let middle = (pause.start + pause.end) / 2
                return CleanUpSuggestion(
                    kind: .pause, span: TimeSpan(start: pause.start + 0.15, end: max(middle, pause.end - 0.15)), confidence: 0.9, status: .removed
                )
            }
            _ = real.timeline.remove(cut)
            for index in cut.indices {
                cut[index].removedSpan = cut[index].span
                cut[index].span = pauses[index]
            }
            real.suggestions = cut
            let plan = RenderPlan(real, purpose: .export(burnsInCaptions: false, shortSide: 1080, frameRate: 30))
            let refusals = await MorphCutMaker().refusals(for: plan, take: take.url, frameRate: 30, shortSide: 1080)
            log("the take's \(pauses.count) pauses (\(refusals.count) may morph): \(Self.tally(refusals))")
        }
        log("take \(String(format: "%.0f", take.duration)) s\(copy == nil ? "" : ", played twice"); thermal \(MotionAnalysisDeviceTests.name(ProcessInfo.processInfo.thermalState))")
        try lines.joined(separator: "\n").write(to: folder.appending(path: "export.txt"), atomically: true, encoding: .utf8)
    }

    /// How many morph, and how many keep the plain cut for each reason.
    private static func tally(_ refusals: [String?]) -> String {
        var counts: [String: Int] = [:]
        for refusal in refusals { counts[refusal ?? "morph", default: 0] += 1 }
        return counts.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
    }
}
#endif
