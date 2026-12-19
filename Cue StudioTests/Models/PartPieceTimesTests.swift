//
//  PartPieceTimesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where a piece of a take plays in its recording (`PartPieceTimes`): from its words heard, cut in the pauses next to them.
@Suite("PartPieceTimes")
struct PartPieceTimesTests {
    private let script = ScriptWords.tokens(in: "One two three. Four five six. Seven eight nine.")

    /// "One two three", a jump over the middle sentence, then "seven eight nine".
    private let heard = [
        CaptionWord(text: "One", start: 0.5, end: 0.8), CaptionWord(text: "two", start: 0.9, end: 1.2),
        CaptionWord(text: "three.", start: 1.3, end: 1.6), CaptionWord(text: "Seven", start: 4, end: 4.3),
        CaptionWord(text: "eight", start: 4.4, end: 4.7), CaptionWord(text: "nine.", start: 4.8, end: 5.1),
    ]

    @Test func eachPieceRunsFromItsFirstWordToItsLastWithABreath() throws {
        let first = try #require(PartPieceTimes.span(of: 0..<3, script: script, heard: heard, language: nil, duration: 6))
        #expect(abs(first.start - 0.2) < 0.000_1 && abs(first.end - 1.9) < 0.000_1)
        let last = try #require(PartPieceTimes.span(of: 6..<9, script: script, heard: heard, language: nil, duration: 6))
        #expect(abs(last.start - 3.7) < 0.000_1 && abs(last.end - 5.4) < 0.000_1)
    }

    /// Words heard close together share the pause between them: neither piece takes the other's word.
    @Test func aShortPauseIsShared() throws {
        var close = heard
        close[3] = CaptionWord(text: "Seven", start: 1.8, end: 2.1)
        let first = try #require(PartPieceTimes.span(of: 0..<3, script: script, heard: close, language: nil, duration: 6))
        #expect(abs(first.end - 1.7) < 0.000_1)
    }

    @Test func wordsNotHeardGiveNothing() {
        #expect(PartPieceTimes.span(of: 3..<6, script: script, heard: heard, language: nil, duration: 6) == nil)
        #expect(PartPieceTimes.span(of: 0..<3, script: script, heard: [], language: nil, duration: 6) == nil)
    }

    /// Without words, a take that jumped over a stretch is shared by how many words each piece says.
    @Test func withoutWordsTheLengthIsSharedByWords() {
        let pieces = [0..<3, 6..<9]
        #expect(PartPieceTimes.shared(0..<3, among: pieces, skipped: [3..<6], duration: 6) == TimeSpan(start: 0, end: 3))
        #expect(PartPieceTimes.shared(6..<9, among: pieces, skipped: [3..<6], duration: 6) == TimeSpan(start: 3, end: 6))
    }

    /// A whole take whose middle a later take redid (decision F) read the middle: it keeps its share, so neither piece plays it.
    @Test func aRedoneMiddleKeepsItsShare() {
        let pieces = [0..<3, 6..<9]
        #expect(PartPieceTimes.shared(0..<3, among: pieces, duration: 9) == TimeSpan(start: 0, end: 3))
        #expect(PartPieceTimes.shared(6..<9, among: pieces, duration: 9) == TimeSpan(start: 6, end: 9))
    }
}
