//
//  PauseJoinExportTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

extension RealExports {
    /// The room under a join, in a real export (`PauseJoin.quietJoins`): a take whose sound never stops (a steady tone standing for the room)
    /// with a pause cut out and a filler cut out. Under the pause's join the sound doesn't dip; under the filler's it still dips, as every
    /// cut did. (The encoder smooths a 12 ms dip: the two joins are compared with each other, not with silence.)
    @MainActor
    @Suite("Pause join export", .serialized)
    struct PauseJoinExportTests {
        /// The quietest 5 ms of the export within 30 ms of `time`, in dB under the level a second away from any cut.
        private func hole(in sound: (samples: [Float], rate: Double), at time: Double) -> Double {
            func rms(_ slice: ArraySlice<Float>) -> Double {
                guard !slice.isEmpty else { return 0 }
                return sqrt(slice.reduce(0) { $0 + Double($1 * $1) } / Double(slice.count))
            }
            let steady = rms(TestVoice.slice(sound.samples, rate: sound.rate, from: 0.5, to: 1.5))
            let windows = stride(from: time - 0.03, to: time + 0.03, by: 0.001).map { start in
                rms(TestVoice.slice(sound.samples, rate: sound.rate, from: start, to: start + 0.005))
            }
            let quietest = windows.min() ?? 0
            return 20 * log10(max(quietest, 1e-9) / max(steady, 1e-9))
        }

        @Test func theRoomIsHeardUnderAPauseJoinAndNotUnderAWordJoin() async throws {
            let clip = try await TestClip.make(seconds: 8, loudSeconds: Set(0..<8))
            defer { try? FileManager.default.removeItem(at: clip) }
            var edit = TakeEdit(sourceDuration: 8, aspect: .portrait)
            edit.voiceEnhancement = .off
            var pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 3, end: 4), confidence: 0.95, status: .removed)
            pause.removedSpan = pause.span
            var filler = CleanUpSuggestion(kind: .filler, span: TimeSpan(start: 6, end: 6.5), text: "um", confidence: 0.9, status: .removed)
            filler.removedSpan = filler.span
            let cut = edit.timeline.remove([pause, filler])
            #expect(cut)
            edit.suggestions = [pause, filler]
            let output = try await VideoExportService().export(videoAt: clip, options: ExportOptions(aspect: .portrait, edit: edit))
            defer { try? FileManager.default.removeItem(at: output) }
            let file = try await AudioTrackExtractor.extract(from: output)
            defer { try? FileManager.default.removeItem(at: file) }
            let sound = try TestVoice.samples(of: file)
            // In the export the pause's join is at 3 s and the filler's at 5 s (one second and half a second gone before them).
            let underPause = hole(in: sound, at: 3)
            let underFiller = hole(in: sound, at: 5)
            #expect(underPause > -3, "no hole under the pause's join: \(underPause) dB")
            #expect(underFiller < underPause - 3, "a cut after a word still dips: \(underFiller) dB against \(underPause) dB")
        }
    }
}
