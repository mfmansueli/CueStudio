//
//  VoicedStretchesTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

@Suite("VoicedStretches")
struct VoicedStretchesTests {
    @Test func aVoiceInSilenceIsOneStretch() {
        var voice = VoicedStretches()
        voice.hear(level: 0, from: 0, to: 1)
        for start in stride(from: 1.0, to: 3.0, by: 0.1) { voice.hear(level: 0.08, from: start, to: start + 0.1) }
        voice.hear(level: 0, from: 3, to: 4)
        #expect(voice.stretches.count == 1)
        #expect(abs(voice.voiced(from: 0, to: 4) - 2) < 0.01)
        #expect(abs(voice.voiced(from: 2.5, to: 4) - 0.5) < 0.01)
    }

    @Test func steadyRoomNoiseIsNotAVoice() {
        var voice = VoicedStretches()
        for start in stride(from: 0.0, to: 10.0, by: 0.1) { voice.hear(level: 0.02, from: start, to: start + 0.1) }
        #expect(voice.voiced(from: 0, to: 10) < 0.2)
    }

    @Test func aVoiceOverRoomNoiseStillCounts() {
        var voice = VoicedStretches()
        for start in stride(from: 0.0, to: 2.0, by: 0.1) { voice.hear(level: 0.01, from: start, to: start + 0.1) }
        for start in stride(from: 2.0, to: 4.0, by: 0.1) { voice.hear(level: 0.1, from: start, to: start + 0.1) }
        #expect(abs(voice.voiced(from: 0, to: 4) - 2) < 0.15)
    }

    @Test func aWhisperUnderTheFloorIsNotAVoice() {
        var voice = VoicedStretches()
        voice.hear(level: 0, from: 0, to: 1)
        voice.hear(level: 0.003, from: 1, to: 2)
        #expect(voice.voiced(from: 0, to: 2) == 0)
    }

    @Test func oldStretchesAreLetGo() {
        var voice = VoicedStretches()
        voice.hear(level: 0.1, from: 0, to: 1)
        voice.hear(level: 0, from: 1, to: 100)
        voice.hear(level: 0.1, from: 100, to: 101)
        #expect(voice.stretches.count == 1)
    }
}
