//
//  AudioFileAnalyzerInputTests.swift
//  Cue StudioTests
//

import AVFAudio
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// The take's sound handed to the speech analyzer: a file whose sound ends before the length it states is read to where its sound
/// ends, instead of ending the captions with -39. `sound-ends-early.m4a` is a person's reading (`human-en-US-2`, FLEURS, CC BY 4.0)
/// put in a video and taken out again with AVAssetExportSession as the editor does (`AudioTrackExtractor`): it states 139,707
/// frames and holds 139,264.
@Suite("AudioFileAnalyzerInput")
struct AudioFileAnalyzerInputTests {
    private static let soundEndsEarly = 139_264

    private func fixture(_ name: String) throws -> URL {
        try TestBundle.url(name, "m4a")
    }

    private func frames(of url: URL, in format: AVAudioFormat) async throws -> (frames: Int, pieces: Int) {
        var frames = 0
        var pieces = 0
        for try await input in AudioFileAnalyzerInput(url: url, format: format) {
            #expect(input.bufferFormat == format)
            frames += Int((input.bufferDuration.seconds * format.sampleRate).rounded())
            pieces += 1
        }
        return (frames, pieces)
    }

    /// The analyzer's kind of sound: 16-bit, one channel.
    private func format(rate: Double) throws -> AVAudioFormat {
        try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: rate, channels: 1, interleaved: false))
    }

    /// The premise: read up to its stated length, the fixture ends with -39 before getting there.
    @Test func theFixtureStatesMoreSoundThanItHolds() throws {
        let file = try AVAudioFile(forReading: try fixture("sound-ends-early"))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4_096))
        var read = 0
        let error = #expect(throws: NSError.self) {
            while file.framePosition < file.length {
                try file.read(into: buffer)
                read += Int(buffer.frameLength)
            }
        }
        #expect(error?.domain == NSOSStatusErrorDomain && error?.code == -39)
        #expect(Int(file.length) > Self.soundEndsEarly)
        #expect(read == Self.soundEndsEarly)
    }

    /// At its own rate: every frame it holds, a piece at a time, and no error.
    @Test func aFileWhoseSoundEndsEarlyIsReadToItsEnd() async throws {
        let read = try await frames(of: try fixture("sound-ends-early"), in: format(rate: 16_000))
        #expect(read.frames == Self.soundEndsEarly)
        #expect(read.pieces > 1)
    }

    /// At another rate: the whole sound, resampled, with the converter's tail.
    @Test func itIsResampledWhole() async throws {
        let halved = try await frames(of: try fixture("sound-ends-early"), in: format(rate: 8_000)).frames
        #expect(abs(halved - Self.soundEndsEarly / 2) <= 8)
    }

    /// A file that holds what it states is read whole.
    @Test func aWholeFileIsReadWhole() async throws {
        let url = try fixture("speech-en-US")
        let file = try AVAudioFile(forReading: url)
        #expect(file.processingFormat.sampleRate == 16_000)
        #expect(try await frames(of: url, in: format(rate: 16_000)).frames == Int(file.length))
    }

    /// A file that isn't there throws when the analyzer asks for its first piece, as reading it straight did.
    @Test func aMissingFileThrows() async throws {
        let url = URL.temporaryDirectory.appending(path: "missing-\(UUID().uuidString).m4a")
        await #expect(throws: (any Error).self) {
            _ = try await frames(of: url, in: format(rate: 16_000))
        }
    }
}
