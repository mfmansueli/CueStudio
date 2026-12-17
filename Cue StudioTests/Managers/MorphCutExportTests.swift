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
    /// six frames around a pause cut out inside the take are the made ones, the video keeps its length, and a 4K export, or a take
    /// with no cut, has none.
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

        private func export(_ clip: URL, edit: TakeEdit?, shortSide: CGFloat? = nil) async throws -> URL {
            var options = ExportOptions(aspect: .portrait, edit: edit)
            options.shortSide = shortSide
            return try await VideoExportService(sounds: RecordingSoundCache(), morphCuts: FakeMorphCuts()).export(videoAt: clip, options: options)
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

        @Test func aFourKExportKeepsThePlainCut() async throws {
            let clip = try await TestClip.make(seconds: 8, loudSeconds: Set(0..<8))
            defer { try? FileManager.default.removeItem(at: clip) }
            let output = try await export(clip, edit: edit(), shortSide: 2160)
            defer { try? FileManager.default.removeItem(at: output) }
            #expect(!isMade(try await TwoToneClip.color(at: CGPoint(x: 0.5, y: 0.5), time: 75.5 / 30, in: output)))
        }
    }
}
