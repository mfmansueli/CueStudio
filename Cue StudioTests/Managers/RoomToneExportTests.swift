//
//  RoomToneExportTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

extension RealExports {
    /// The room under a cut between two recordings, in a real export (`RoomTonePlan`, `RoomToneTrack`): two takes whose sound never
    /// stops (a steady hiss standing for the room, `TestClip`'s noise), joined. With a pause heard in each, the dip at the cut is filled with their room;
    /// without one, it dips as in 1.0.2. (The encoder smooths a 12 ms dip: the two exports are compared with each other.)
    @MainActor
    @Suite("Room tone export", .serialized)
    struct RoomToneExportTests {
        /// The quietest 5 ms of the export within 30 ms of `time`, in dB under the level a second away from any cut.
        private func hole(in sound: (samples: [Float], rate: Double), at time: Double) -> Double {
            func rms(_ slice: ArraySlice<Float>) -> Double {
                guard !slice.isEmpty else { return 0 }
                return sqrt(slice.reduce(0) { $0 + Double($1 * $1) } / Double(slice.count))
            }
            let steady = rms(TestVoice.slice(sound.samples, rate: sound.rate, from: 1, to: 2))
            let windows = stride(from: time - 0.03, to: time + 0.03, by: 0.001).map { start in
                rms(TestVoice.slice(sound.samples, rate: sound.rate, from: start, to: start + 0.005))
            }
            return 20 * log10(max(windows.min() ?? 0, 1e-9) / max(steady, 1e-9))
        }

        private func exported(take: URL, part name: String, pauses: Bool) async throws -> Double {
            var edit = TakeEdit(sourceDuration: 4, aspect: .portrait)
            edit.voiceEnhancement = .off
            var source = ClipSource(fileName: name, duration: 4, title: "Part 2")
            source.id = UUID()
            edit.sources = [source]
            edit.timeline.insertClip(source: source.id, duration: 4)
            if pauses {
                var partPause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 0.5, end: 1.2), confidence: 0.9)
                partPause.sourceID = source.id
                edit.suggestions = [CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 2.5, end: 3.2), confidence: 0.9), partPause]
            }
            let output = try await VideoExportService(sounds: RecordingSoundCache()).export(
                videoAt: take, options: ExportOptions(aspect: .portrait, edit: edit)
            )
            defer { try? FileManager.default.removeItem(at: output) }
            let file = try await AudioTrackExtractor.extract(from: output)
            defer { try? FileManager.default.removeItem(at: file) }
            return hole(in: try TestVoice.samples(of: file), at: 4)
        }

        @Test func theRoomFillsTheDipBetweenTwoRecordings() async throws {
            let take = try await TestClip.make(seconds: 4, loudSeconds: Set(0..<4), noise: true)
            let part = try await TestClip.make(seconds: 4, loudSeconds: Set(0..<4), noise: true)
            let name = try EditMediaFiles.link(part)
            defer {
                for url in [take, part, EditMediaFiles.url(for: name)] { try? FileManager.default.removeItem(at: url) }
            }
            let dipped = try await exported(take: take, part: name, pauses: false)
            let filled = try await exported(take: take, part: name, pauses: true)
            // 18/12/2026 in the Simulator: the cut's hole -8.3 dB dipped, -0.9 dB with the room.
            #expect(filled > dipped + 3, "the room fills the dip: \(filled) dB against \(dipped) dB")
        }
    }
}
