//
//  PauseJoinTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where a pause is cut (`PauseJoin`): between the words, with a breath that follows the script; as always without them.
@Suite("PauseJoin")
struct PauseJoinTests {
    private func pause(_ start: TimeInterval, _ end: TimeInterval) -> CleanUpSuggestion {
        CleanUpSuggestion(kind: .pause, span: TimeSpan(start: start, end: end), confidence: 0.95)
    }

    /// A pause found before, or with no words around it, is cut exactly as in 1.0.2.
    @Test func withoutWordsAPauseIsCutAsAlways() {
        let old = pause(10, 12)
        #expect(old.cut(leaving: .natural) == TimeSpan(start: 10, end: 12))
        #expect(abs((old.cut(leaving: .tight)?.start ?? 0) - 9.94) < 0.0001)
        #expect(PauseJoin.marked([old], words: [], followsScript: true) == [old])
    }

    @Test func theBreathFollowsThePunctuationAndTheChoice() {
        for stop in [PauseJoin.Stop.sentence, PauseJoin.Stop.clause, PauseJoin.Stop.none, nil] {
            #expect(PauseJoin.breath(.tight, after: stop) < PauseJoin.breath(.natural, after: stop))
            #expect(PauseJoin.breath(.natural, after: stop) < PauseJoin.breath(.relaxed, after: stop))
        }
        #expect(PauseJoin.breath(.natural, after: .sentence) > PauseJoin.breath(.natural, after: .clause))
        #expect(PauseJoin.breath(.natural, after: .clause) > PauseJoin.breath(.natural, after: PauseJoin.Stop.none))
        #expect(PauseJoin.breath(.natural, after: .clause) == PauseGap.natural.seconds)
        var sentence = pause(10, 12)
        sentence.stop = .sentence
        let cut = sentence.cut(leaving: .natural)
        #expect(cut.map { abs($0.start - 10.06) < 0.0001 && abs($0.end - 11.94) < 0.0001 } == true, "longer breath after a full stop")
    }

    @Test func theMarksAreTheScripts() {
        #expect(PauseJoin.stop(after: "ideia.") == .sentence)
        #expect(PauseJoin.stop(after: "disse.”") == .sentence)
        #expect(PauseJoin.stop(after: "なに？") == .sentence)
        #expect(PauseJoin.stop(after: "então,") == .clause)
        #expect(PauseJoin.stop(after: "parte:") == .clause)
        #expect(PauseJoin.stop(after: "caderno") == PauseJoin.Stop.none)
    }

    /// The words only narrow a cut: never into a word, never wider than the pause allowed.
    @Test func aCutNeverTakesAWord() throws {
        var tight = pause(10, 12)
        tight.wordsAround = TimeSpan(start: 10.05, end: 11.9)
        #expect(tight.cut(leaving: .natural) == TimeSpan(start: 10.05, end: 11.9))
        var loose = pause(10, 12)
        loose.wordsAround = TimeSpan(start: 9, end: 13)
        #expect(loose.cut(leaving: .natural) == TimeSpan(start: 10, end: 12))
        var removed = tight
        removed.status = .removed
        removed.removedSpan = TimeSpan(start: 10.5, end: 11)
        #expect(removed.cut(leaving: .natural) == TimeSpan(start: 10.5, end: 11), "a cut made never moves")
    }

    @Test func thePausesKnowTheirWords() throws {
        let words = [
            CaptionWord(text: "ideia.", start: 0, end: 1), CaptionWord(text: "Eu", start: 2, end: 2.3),
            CaptionWord(text: "anoto", start: 4, end: 4.4, isEstimated: true), CaptionWord(text: "sempre", start: 5, end: 5.4, isEstimated: true),
        ]
        let marked = PauseJoin.marked([pause(1.2, 1.8), pause(4.5, 4.9)], words: words, followsScript: true)
        #expect(marked[0].wordsAround == TimeSpan(start: 1, end: 2) && marked[0].stop == .sentence)
        #expect(marked[1].wordsAround == nil && marked[1].stop == nil, "words timed together say nothing")
        #expect(PauseJoin.marked([pause(1.2, 1.8)], words: words, followsScript: false)[0].stop == nil)
    }

    /// Clean up hears a take read from its script: the pause after a sentence keeps more breath.
    @Test func cleanUpMarksThePausesItHears() throws {
        let words = [("Uma", 0.0, 0.4), ("ideia", 0.5, 1.0), ("eu", 2.0, 2.3), ("anoto", 2.4, 2.9), ("cedo", 3.0, 3.4)]
            .map { TimedWord(text: $0.0, start: $0.1, end: $0.2) }
        let transcript = TakeTranscript(words: words, languageCode: "pt")
        let silence = PauseDetection.Pause(cut: TimeSpan(start: 1.12, end: 1.88), silence: TimeSpan(start: 1, end: 2), isClear: true)
        let findings = CleanUpAnalyzer.findings(
            pauses: PauseDetection(hearing: .clear, pauses: [silence]), transcript: transcript, script: "Uma ideia. Eu anoto cedo."
        )
        let found = try #require(findings.suggestions.first { $0.kind == .pause })
        #expect(found.wordsAround == TimeSpan(start: 1, end: 2))
        #expect(found.stop == .sentence)
        let unscripted = CleanUpAnalyzer.findings(pauses: PauseDetection(hearing: .clear, pauses: [silence]), transcript: transcript)
        #expect(unscripted.suggestions.first { $0.kind == .pause }?.stop == nil)
    }
}
