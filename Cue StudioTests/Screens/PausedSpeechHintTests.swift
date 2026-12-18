//
//  PausedSpeechHintTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("PausedSpeechHint")
struct PausedSpeechHintTests {
    private func heard(_ hint: inout PausedSpeechHint, speaking: Bool, from start: TimeInterval, for seconds: TimeInterval, applies: Bool = true) {
        var time = start
        while time <= start + seconds {
            hint.hear(speaking: speaking, at: time, applies: applies)
            time += 0.1
        }
    }

    @Test func aMomentOfVoiceWhileTheTextWaitsAsksForPlay() {
        var hint = PausedSpeechHint()
        heard(&hint, speaking: true, from: 0, for: 0.5)
        #expect(!hint.isShown, "not at once")
        heard(&hint, speaking: true, from: 0.6, for: 0.6)
        #expect(hint.isShown)
        // It stays while the creator pauses between sentences, until the text plays.
        heard(&hint, speaking: false, from: 2, for: 3)
        #expect(hint.isShown)
        hint.hear(speaking: true, at: 6, applies: false)
        #expect(!hint.isShown)
    }

    @Test func silenceAndShortSoundsNeverAsk() {
        var hint = PausedSpeechHint()
        heard(&hint, speaking: false, from: 0, for: 10)
        for start in stride(from: 10.0, to: 20, by: 1) {
            heard(&hint, speaking: true, from: start, for: 0.5)
            heard(&hint, speaking: false, from: start + 0.6, for: 0.3)
        }
        #expect(!hint.isShown)
    }

    @Test func playingOrNotRecordingNeverAsks() {
        var hint = PausedSpeechHint()
        heard(&hint, speaking: true, from: 0, for: 5, applies: false)
        #expect(!hint.isShown)
    }
}
