//
//  PauseJoinTests.swift
//  Cue StudioTests
//

import CoreMedia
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

    /// Under a join where a pause was cut the room is still heard: no dip; after a word cut the sound still dips against a click.
    @Test func theRoomIsKeptUnderAPauseJoin() throws {
        var timeline = EditTimeline(sourceDuration: 30)
        var removed = pause(10, 12)
        removed.status = .removed
        removed.removedSpan = TimeSpan(start: 10, end: 12)
        var word = CleanUpSuggestion(kind: .filler, span: TimeSpan(start: 20, end: 20.5), text: "um", confidence: 0.9, status: .removed)
        word.removedSpan = word.span
        let cut = timeline.remove([removed, word])
        #expect(cut)
        let quiet = PauseJoin.quietJoins(in: timeline, suggestions: [removed, word])
        #expect(quiet == [1])
        let levels = EditedComposition.levels(for: timeline, quietJoins: quiet) { _ in true }.filter { $0.duration > 0 }
        let pauseJoin: TimeInterval = 10
        #expect(!levels.contains { abs($0.start - pauseJoin) < 0.05 }, "no dip under the pause's join")
        #expect(levels.filter { $0.toVolume == 0 || $0.fromVolume == 0 }.count == 2, "the filler's join still dips to silence")
        // The ramps stay apart on the clock (two at once stop the app).
        let ramps = VolumeRamp.scheduled(levels)
        for (one, next) in zip(ramps, ramps.dropFirst()) { #expect(one.range.end <= next.range.start) }
        #expect(PauseJoin.quietJoins(in: timeline, suggestions: []).isEmpty, "an edit without pause cuts is as before")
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

    /// A pause with no word before it (or after it) joins over the silence it was heard as on that side: a laugh or a sound may be there.
    @Test func aPauseWithNoWordOnASideJoinsOverItsSilence() throws {
        for (words, expected) in [
            (TimeSpan(start: 0, end: 12.12), TimeSpan(start: 9.88, end: 12.12)),
            (TimeSpan(start: 9.88, end: CleanUpSuggestion.noWordAfter), TimeSpan(start: 9.88, end: 12.12)),
            (TimeSpan(start: 9.5, end: 12.3), TimeSpan(start: 9.5, end: 12.3)),
        ] {
            var removed = pause(10, 12)
            removed.wordsAround = words
            removed.status = .removed
            removed.removedSpan = removed.span
            let before = EditSegment(span: TimeSpan(start: 2, end: 10)), after = EditSegment(span: TimeSpan(start: 12, end: 20))
            let silence = try #require(PauseJoin.silence(between: before, and: after, in: [removed]))
            #expect(abs(silence.start - expected.start) < 0.000_1 && abs(silence.end - expected.end) < 0.000_1)
        }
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
