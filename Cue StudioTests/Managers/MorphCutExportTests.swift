//
//  MorphCutExportTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

extension RealExports {
    /// The morph cut in a real export, with frames that show where they go (`FakeMorphCuts`: the Simulator has no frame processors): the
    /// six frames around a pause cut out inside the take are the made ones, the video keeps its length, a 4K export of the take (drawn
    /// at its size) has them too, and a take with no cut has none.
    @MainActor
    @Suite("Morph cut export", .serialized)
    struct MorphCutExportTests {
        /// An 8 s take with the pause heard from 2 s to 4.5 s, of which 2.5 s to 4 s is cut out: the cut plays at 2.5 s, and frames 72 to 77
        /// (2.4 s to 2.6 s) are made.
        private func edit() -> TakeEdit {
            var edit = TakeEdit(sourceDuration: 8, aspect: .portrait)
            edit.voiceEnhancement = .off
            var pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 2.5, end: 4), confidence: 0.95, status: .removed)
            _ = edit.timeline.remove([pause])
            pause.span = TimeSpan(start: 2, end: 4.5)
            pause.removedSpan = TimeSpan(start: 2.5, end: 4)
            edit.suggestions = [pause]
            return edit
        }

        /// The fake's made frames are white, a color no second of `TestClip` has.
        private func isMade(_ color: [Int]) -> Bool { color.allSatisfy { $0 > 225 } }

        private func export(_ clip: URL, edit: TakeEdit?, shortSide: CGFloat? = nil, morphCuts: FakeMorphCuts = FakeMorphCuts()) async throws -> URL {
            var options = ExportOptions(aspect: .portrait, edit: edit)
            options.shortSide = shortSide
            return try await VideoExportService(sounds: RecordingSoundCache(), morphCuts: morphCuts).export(videoAt: clip, options: options)
        }

        /// The first test of every stage: a take with no cut exports as in 1.0.2.
        @Test func aTakeWithNoCutHasNoMadeFrame() async throws {
            let clip = try await TestClip.make(seconds: 4, loudSeconds: Set(0..<4))
            defer { try? FileManager.default.removeItem(at: clip) }
            let output = try await export(clip, edit: TakeEdit(sourceDuration: 4, aspect: .portrait))
            defer { try? FileManager.default.removeItem(at: output) }
            for time in [1.0, 2.5] { #expect(!isMade(try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: time, in: output))) }
        }

        @Test func theFramesAroundAPauseCutAreTheMadeOnesAndTheLengthStays() async throws {
            let clip = try await TestClip.make(seconds: 8, loudSeconds: Set(0..<8))
            defer { try? FileManager.default.removeItem(at: clip) }
            let edit = edit()
            let output = try await export(clip, edit: edit)
            defer { try? FileManager.default.removeItem(at: output) }
            for frame in [72, 74, 75, 77] {
                let color = try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: (Double(frame) + 0.5) / 30, in: output)
                #expect(isMade(color), "frame \(frame): \(color)")
            }
            for time in [1.0, (70.5 / 30), (79.5 / 30), 5.0] {
                #expect(!isMade(try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: time, in: output)), "at \(time) s")
            }
            let length = try await AVURLAsset(url: output).load(.duration).seconds
            #expect(abs(length - edit.editedDuration) < 0.05, "\(length) s for \(edit.editedDuration) s")
        }

        /// Two pauses cut out, the first judged ahead of the export to morph, the second never judged, and the export judging none
        /// (cap 0): the first is made, the second keeps the plain cut, real frames.
        @Test func aCutNotJudgedKeepsThePlainCut() async throws {
            let clip = try await TestClip.make(seconds: 8, loudSeconds: Set(0..<8))
            defer { try? FileManager.default.removeItem(at: clip) }
            var edit = TakeEdit(sourceDuration: 8, aspect: .portrait)
            edit.voiceEnhancement = .off
            let pauses = [(TimeSpan(start: 1, end: 2.5), TimeSpan(start: 1.5, end: 2)), (TimeSpan(start: 4, end: 6), TimeSpan(start: 4.5, end: 5.5))]
            for (heard, removed) in pauses {
                var pause = CleanUpSuggestion(kind: .pause, span: removed, confidence: 0.95, status: .removed)
                _ = edit.timeline.remove([pause])
                pause.span = heard
                pause.removedSpan = removed
                edit.suggestions.append(pause)
            }
            let joins = MorphCutPlan.joins(in: edit, frameRate: 30) { _ in 640 }
            #expect(joins.map(\.frames) == [42..<48, 117..<123])
            let answers = JoinAnswers()
            let judged = try #require(joins.first)
            answers.setMorphs(true, at: JoinAnswers.Cut(clip, end: judged.before, start: judged.after))
            let morphCuts = FakeMorphCuts(gate: MorphCutChoice(answers: answers, cap: 0))
            let output = try await export(clip, edit: edit, morphCuts: morphCuts)
            defer { try? FileManager.default.removeItem(at: output) }
            for frame in [42, 45, 47] {
                #expect(isMade(try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: (Double(frame) + 0.5) / 30, in: output)))
            }
            for frame in [117, 120, 122] {
                let color = try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: (Double(frame) + 0.5) / 30, in: output)
                #expect(!isMade(color), "frame \(frame), not judged: \(color)")
            }
        }

        /// An export never scales a recording up: a 4K export of a smaller recording is drawn at its size, and morphs like it.
        @Test func aFourKExportOfASmallerRecordingMorphs() async throws {
            let clip = try await TestClip.make(seconds: 8, loudSeconds: Set(0..<8))
            defer { try? FileManager.default.removeItem(at: clip) }
            let output = try await export(clip, edit: edit(), shortSide: 2160)
            defer { try? FileManager.default.removeItem(at: output) }
            #expect(isMade(try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: 75.5 / 30, in: output)))
        }
    }
}
