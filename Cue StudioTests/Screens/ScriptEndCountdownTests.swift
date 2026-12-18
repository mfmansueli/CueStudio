//
//  ScriptEndCountdownTests.swift
//  Cue Studio
//

import Testing
@testable import Cue_Studio

@Suite("ScriptEndCountdown")
struct ScriptEndCountdownTests {
    @Test func countsFromTheEndWhenTheCreatorIsQuiet() {
        var countdown = ScriptEndCountdown()
        countdown.textEnded(speaking: false, at: 10)
        #expect(countdown.remaining(at: 10) == 5)
        #expect(countdown.remaining(at: 11.2) == 4)
        #expect(countdown.remaining(at: 14.9) == 1)
        #expect(!countdown.isDone(at: 14.9))
        #expect(countdown.isDone(at: 15))
    }

    /// The last word is still being said when the tracker hears it: nothing counts until the creator stops.
    @Test func waitsForTheLastWordToEnd() {
        var countdown = ScriptEndCountdown()
        countdown.textEnded(speaking: true, at: 10)
        #expect(countdown.remaining(at: 12) == nil)
        #expect(!countdown.isShown)
        countdown.hear(speaking: false, at: 10.6)
        #expect(countdown.remaining(at: 10.6) == 5)
        #expect(countdown.isDone(at: 15.6))
    }

    /// An ending said off the script holds it; the next quiet starts it over from 5.
    @Test func speakingHoldsItAndTheNextQuietStartsOver() {
        var countdown = ScriptEndCountdown()
        countdown.textEnded(speaking: false, at: 10)
        countdown.hear(speaking: true, at: 13)
        #expect(countdown.remaining(at: 14) == nil)
        #expect(!countdown.isDone(at: 30))
        countdown.hear(speaking: false, at: 30)
        #expect(countdown.remaining(at: 30) == 5)
        #expect(!countdown.isDone(at: 34.9))
        #expect(countdown.isDone(at: 35))
    }

    @Test func aTapKeepsTheTakeRecording() {
        var countdown = ScriptEndCountdown()
        countdown.textEnded(speaking: false, at: 10)
        countdown.keepRecording()
        #expect(countdown.phase == .kept)
        countdown.hear(speaking: true, at: 11)
        countdown.hear(speaking: false, at: 12)
        countdown.textEnded(speaking: false, at: 20)
        #expect(countdown.remaining(at: 20) == nil)
        #expect(!countdown.isDone(at: 100))
    }

    @Test func nothingCountsBeforeTheEnd() {
        var countdown = ScriptEndCountdown()
        countdown.hear(speaking: false, at: 1)
        countdown.keepRecording()
        #expect(countdown.phase == .idle)
        #expect(!countdown.isDone(at: 100))
    }

    @Test func aResetForgetsTheCountdown() {
        var countdown = ScriptEndCountdown()
        countdown.textEnded(speaking: false, at: 10)
        countdown.reset()
        #expect(countdown.phase == .idle)
        countdown.textEnded(speaking: false, at: 20)
        #expect(countdown.remaining(at: 20) == 5)
    }
}
