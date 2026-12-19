//
//  CleanUpEndTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Cut long pauses at the video's end: the silence after the take's last sound, trimmed to half a second after it, never into the
/// voice; only a take, and never under a text, photo or video that ends in what would go.
@Suite("Clean up end")
struct CleanUpEndTests {
    /// A 10 s take silent from 8.7 s (the first part of the video in parts measured on 19/12/2026).
    private let timeline = EditTimeline(sourceDuration: 10)
    private let closing = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 8.82, end: 9.88), confidence: 0.95)
    private let isTake: (UUID?) -> Bool = { $0 == nil }

    private func proposal(
        _ timeline: EditTimeline? = nil, words: [CaptionWord] = [], visualEnds: [TimeInterval] = [], isTake: ((UUID?) -> Bool)? = nil
    ) -> CleanUpEnd.Proposal? {
        CleanUpEnd.proposal(
            timeline: timeline ?? self.timeline, pauses: [closing], words: words, visualEnds: visualEnds, isTake: isTake ?? self.isTake
        )
    }

    @Test func theEndKeepsHalfASecondAfterTheLastSound() throws {
        let end = try #require(proposal())
        #expect(abs(end.to - (8.7 + CleanUpEnd.margin)) < 0.000_1)
        #expect(end.from == 10)
        #expect(abs(end.saving - 0.8) < 0.000_1)
        #expect(end.pauseID == closing.id)
        #expect(!end.keepsOutro)
        let trimmed = try #require(CleanUpEnd.trimmed(timeline, to: end))
        #expect(abs(trimmed.editedDuration - 9.2) < 0.000_1)
    }

    /// A word heard later than the silence began only moves the end later.
    @Test func aWordHeardLaterMovesTheEndLater() throws {
        let words = [CaptionWord(text: "fim", start: 8.5, end: 8.9)]
        #expect(abs(try #require(proposal(words: words)).to - 9.4) < 0.000_1)
        let earlier = [CaptionWord(text: "fim", start: 8.3, end: 8.6)]
        #expect(abs(try #require(proposal(words: earlier)).to - 9.2) < 0.000_1)
    }

    /// Before you edit has no transcript yet: the words around the silence, as Clean up heard them, keep a soft last word.
    @Test func aSoftWordHeardInsideTheSilenceIsNeverTrimmed() throws {
        func proposal(_ words: TimeSpan) -> CleanUpEnd.Proposal? {
            var soft = closing
            soft.wordsAround = words
            return CleanUpEnd.proposal(timeline: timeline, pauses: [soft], words: [], visualEnds: [], isTake: isTake)
        }
        #expect(abs(try #require(proposal(TimeSpan(start: 9.3, end: CleanUpSuggestion.noWordAfter))).to - 9.8) < 0.000_1)
        #expect(abs(try #require(proposal(TimeSpan(start: 8.7, end: CleanUpSuggestion.noWordAfter))).to - 9.2) < 0.000_1)
        #expect(proposal(TimeSpan(start: 8.6, end: 9.6)) == nil, "a word said near the end")
        #expect(proposal(TimeSpan(start: 0, end: 9.6)) == nil, "the only word is said there")
        #expect(proposal(TimeSpan(start: 9.9, end: CleanUpSuggestion.noWordAfter)) == nil)
    }

    @Test func speechRunningToTheEndIsNotTrimmed() {
        #expect(proposal(words: [CaptionWord(text: "fim", start: 9.8, end: 10.2)]) == nil)
    }

    @Test func aVisualEndingInWhatWouldGoKeepsTheEnd() throws {
        #expect(try #require(proposal(visualEnds: [9.5])).keepsOutro)
        #expect(try #require(proposal(visualEnds: [9.1])).keepsOutro == false)
    }

    /// A video brought in from Photos is the creator's outro: never trimmed.
    @Test func onlyATakeIsTrimmed() {
        #expect(proposal(isTake: { _ in false }) == nil)
    }

    /// A clip with no sound at all is there for what it shows.
    @Test func aSilentClipStaysWhole() {
        let all = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 0.12, end: 9.88), confidence: 0.95)
        #expect(CleanUpEnd.proposal(timeline: timeline, pauses: [all], words: [], visualEnds: [], isTake: isTake) == nil)
    }

    @Test func aShortTailStays() {
        // Silent from 9.6 s: 0.4 s of quiet, less than the half second kept and the least worth trimming.
        let short = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 9.72, end: 9.88), confidence: 0.95)
        #expect(CleanUpEnd.proposal(timeline: timeline, pauses: [short], words: [], visualEnds: [], isTake: isTake) == nil)
    }
}
