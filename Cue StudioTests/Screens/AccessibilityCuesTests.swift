//
//  AccessibilityCuesTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// What changes with VoiceOver and Differentiate Without Color on, and only then (`DESIGN_PROJECT.md` §65): the recorder's microphone dot
/// and Year in review's pace.
@MainActor
@Suite("Accessibility cues")
struct AccessibilityCuesTests {
    /// Gray beside green says no input is connected yet: with Differentiate Without Color on the dot is an empty ring. Connected, off
    /// ("Microphone off" says it) or with the setting off, it stays the dot it always was.
    @Test func theMicrophoneDotIsARingOnlyWhenItsColorWouldBeAlone() {
        #expect(AudioInputPill.dotIsRing(differentiateWithoutColor: true, isAllowed: true, isConnected: false))
        #expect(!AudioInputPill.dotIsRing(differentiateWithoutColor: true, isAllowed: true, isConnected: true))
        #expect(!AudioInputPill.dotIsRing(differentiateWithoutColor: true, isAllowed: false, isConnected: false))
        #expect(!AudioInputPill.dotIsRing(differentiateWithoutColor: false, isAllowed: true, isConnected: false))
    }

    /// The story moves on every 3.2 s by itself, except with Reduce Motion or VoiceOver (a slide would go while it is read).
    @Test func yearInReviewWaitsForVoiceOver() {
        #expect(YearInReviewView.advancesByItself(reduceMotion: false, voiceOver: false))
        #expect(!YearInReviewView.advancesByItself(reduceMotion: false, voiceOver: true))
        #expect(!YearInReviewView.advancesByItself(reduceMotion: true, voiceOver: false))
    }
}
