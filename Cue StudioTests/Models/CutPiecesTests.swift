//
//  CutPiecesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// No automatic cut leaves a piece shorter than 0.3 s between two cuts or between a cut and a clip's edge: a silent one goes with the
/// cut beside it, one that holds sound grows into the pauses cut beside it (never into a word being cut, never into itself), and
/// pieces at least that long stay exactly as they were.
@Suite("Cut pieces")
struct CutPiecesTests {
    private func pause(_ start: TimeInterval, _ end: TimeInterval, source: UUID? = nil) -> CleanUpSuggestion {
        CleanUpSuggestion(kind: .pause, span: TimeSpan(start: start, end: end), confidence: 0.95, sourceID: source)
    }

    private func word(_ kind: CleanUpKind, _ start: TimeInterval, _ end: TimeInterval) -> CleanUpSuggestion {
        CleanUpSuggestion(kind: kind, span: TimeSpan(start: start, end: end), text: "um", confidence: 0.9)
    }

    private func spans(_ cuts: [CleanUpSuggestion]) -> [TimeSpan] { cuts.map(\.span) }

    private func close(_ a: [TimeSpan], _ b: [TimeSpan]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { abs($0.start - $1.start) < 0.000_1 && abs($0.end - $1.end) < 0.000_1 }
    }

    @Test func pausesInTheMiddleWithNormalPiecesStayAsTheyAre() {
        let timeline = EditTimeline(sourceDuration: 20)
        let cuts = [pause(4.12, 5.08), pause(9.12, 9.98), pause(16.32, 17.68)]
        let silences = [TimeSpan(start: 4, end: 5.2), TimeSpan(start: 9, end: 10.1), TimeSpan(start: 16.2, end: 17.8)]
        #expect(CutPieces.tidied(cuts, in: timeline, silences: [nil: silences]) == cuts)
    }

    /// The breath a pause cut keeps before an "um" right after it: silent, so it goes with the pause and the cuts meet.
    @Test func aSilentPieceBetweenTwoCutsGoes() {
        let timeline = EditTimeline(sourceDuration: 20)
        let cuts = [pause(1, 2), word(.filler, 2.12, 2.4)]
        let tidied = CutPieces.tidied(cuts, in: timeline, silences: [nil: [TimeSpan(start: 0.88, end: 2.12)]])
        #expect(close(spans(tidied), [TimeSpan(start: 1, end: 2.12), TimeSpan(start: 2.12, end: 2.4)]))
    }

    /// A filler or a repeat at a recording's edge, with only silence heard between it and the edge, runs to the edge.
    @Test func aWordCutRunsToTheEdgeOverSilence() {
        let timeline = EditTimeline(sourceDuration: 10)
        let silences = [TimeSpan(start: 0, end: 0.32), TimeSpan(start: 9.7, end: 10)]
        let tidied = CutPieces.tidied(
            [word(.retake, 0.25, 1.5), word(.filler, 9.5, 9.75)], in: timeline, silences: [nil: silences]
        )
        #expect(close(spans(tidied), [TimeSpan(start: 0, end: 1.5), TimeSpan(start: 9.5, end: 10)]))
    }

    /// "um … uh" with a breath too short for a pause between them: no word in it, so it goes, and the cuts meet.
    @Test func aBreathBetweenTwoUmsGoes() {
        let timeline = EditTimeline(sourceDuration: 20)
        var first = word(.filler, 2, 2.3)
        first.wordsAround = TimeSpan(start: 1.6, end: 2.5)
        var second = word(.filler, 2.5, 2.9)
        second.wordsAround = TimeSpan(start: 2.3, end: 3.1)
        let tidied = CutPieces.tidied([first, second], in: timeline, silences: [:])
        #expect(close(spans(tidied), [TimeSpan(start: 2, end: 2.5), TimeSpan(start: 2.5, end: 2.9)]))
    }

    /// An "um" that is the first or the last word, a breath from the edge: the breath goes with it. With a word there, it stays.
    @Test func anUmNearTheEdgeTakesTheBreathNeverAWord() {
        let timeline = EditTimeline(sourceDuration: 10)
        var first = word(.filler, 0.25, 0.6)
        first.wordsAround = TimeSpan(start: 0, end: 0.8)
        var last = word(.filler, 9.5, 9.8)
        last.wordsAround = TimeSpan(start: 9.2, end: CleanUpSuggestion.noWordAfter)
        var tidied = CutPieces.tidied([first, last], in: timeline, silences: [:])
        #expect(close(spans(tidied), [TimeSpan(start: 0, end: 0.6), TimeSpan(start: 9.5, end: 10)]))
        first.wordsAround = TimeSpan(start: 0.22, end: 0.8)
        last.wordsAround = TimeSpan(start: 9.2, end: 9.82)
        tidied = CutPieces.tidied([first, last], in: timeline, silences: [:])
        #expect(close(spans(tidied), [TimeSpan(start: 0.25, end: 0.6), TimeSpan(start: 9.5, end: 9.8)]))
    }

    /// The tap on Record before a pause, with no word there: it goes, to the edge. A word that short stays, and gets its time.
    @Test func aTapAtTheEdgeGoesAWordStays() throws {
        let timeline = EditTimeline(sourceDuration: 10)
        var opening = pause(0.17, 1)
        opening.wordsAround = TimeSpan(start: 0, end: 1.12)
        let silences = [TimeSpan(start: 0.05, end: 1.12), TimeSpan(start: 9, end: 9.95)]
        #expect(close(spans(CutPieces.tidied([opening], in: timeline, silences: [nil: silences])), [TimeSpan(start: 0, end: 1)]))
        opening.wordsAround = TimeSpan(start: 0.05, end: 1.2)
        #expect(close(spans(CutPieces.tidied([opening], in: timeline, silences: [nil: silences])), [TimeSpan(start: 0.3, end: 1)]))
        // The last word, 0.05 s from the end: the cut stops before it (Tight), and it gets its 0.3 s.
        var ending = pause(9.12, 9.88)
        ending.wordsAround = TimeSpan(start: 8.9, end: 9.94)
        let cut = try #require(ending.removal(leaving: .tight, recordingLength: 10))
        #expect(cut.span.end <= 9.94)
        let tidied = CutPieces.tidied([cut], in: timeline, silences: [nil: [TimeSpan(start: 9, end: 10)]], words: [nil: [TimeSpan(start: 9.94, end: 10)]])
        #expect(close(spans(tidied), [TimeSpan(start: 9.06, end: 9.7)]))
    }

    /// A click between two pauses, no word by both: it goes. When one of them places a word there, it stays and grows.
    @Test func bothCutsMustSayNoWordIsThere() {
        let timeline = EditTimeline(sourceDuration: 20)
        let silences = [TimeSpan(start: 0.88, end: 2.05), TimeSpan(start: 2.15, end: 3.12)]
        var before = pause(1, 2)
        before.wordsAround = TimeSpan(start: 0.8, end: 3.2)
        var after = pause(2.2, 3)
        after.wordsAround = TimeSpan(start: 0.8, end: 3.2)
        var tidied = CutPieces.tidied([before, after], in: timeline, silences: [nil: silences])
        #expect(close(spans(tidied), [TimeSpan(start: 1, end: 2.2), TimeSpan(start: 2.2, end: 3)]))
        after.wordsAround = TimeSpan(start: 2.15, end: 3.2)
        tidied = CutPieces.tidied([before, after], in: timeline, silences: [nil: silences])
        #expect(close(spans(tidied), [TimeSpan(start: 1, end: 1.95), TimeSpan(start: 2.25, end: 3)]))
    }

    /// A short sound between two pause cuts (a short word, said between two long pauses) stays and grows to 0.3 s, half into each
    /// pause: the word whole, with more breath around it.
    @Test func aPieceWithSoundGrowsIntoThePausesAroundIt() throws {
        let timeline = EditTimeline(sourceDuration: 20)
        let silences = [TimeSpan(start: 0.88, end: 2.05), TimeSpan(start: 2.15, end: 3.12)]
        let tidied = CutPieces.tidied([pause(1, 2), pause(2.2, 3)], in: timeline, silences: [nil: silences])
        #expect(close(spans(tidied), [TimeSpan(start: 1, end: 1.95), TimeSpan(start: 2.25, end: 3)]))
        let piece = TimeSpan(start: tidied[0].span.end, end: tidied[1].span.start)
        #expect(abs(piece.duration - CutPieces.minimumPiece) < 0.000_1)
        #expect(piece.start <= 2.05 && piece.end >= 2.15, "the sound whole")
    }

    /// Beside a word being cut, the piece grows only into the pause: no part of the "um" comes back.
    @Test func aPieceNeverGrowsIntoAWordBeingCut() {
        let timeline = EditTimeline(sourceDuration: 20)
        let silences = [TimeSpan(start: 0.88, end: 2.05)]
        let tidied = CutPieces.tidied([pause(1, 2), word(.filler, 2.2, 2.5)], in: timeline, silences: [nil: silences])
        #expect(close(spans(tidied), [TimeSpan(start: 1, end: 1.9), TimeSpan(start: 2.2, end: 2.5)]))
    }

    /// A pause cut too short to give the piece its time isn't cut: the piece plays on into its silence.
    @Test func aPauseCutGivenAwayIsNotCut() {
        let timeline = EditTimeline(sourceDuration: 20)
        let tidied = CutPieces.tidied([pause(1.85, 2), word(.filler, 2.2, 2.5)], in: timeline, silences: [nil: []])
        #expect(tidied.map(\.kind) == [.filler])
    }

    /// A word heard where the loudness was low (a soft word) is never taken for silence.
    @Test func aHeardWordIsNeverTakenForSilence() {
        let timeline = EditTimeline(sourceDuration: 20)
        let cuts = [pause(1, 2), pause(2.2, 3)]
        let silences = [TimeSpan(start: 0.88, end: 3.12)]
        let tidied = CutPieces.tidied(cuts, in: timeline, silences: [nil: silences], words: [nil: [TimeSpan(start: 2.05, end: 2.15)]])
        #expect(close(spans(tidied), [TimeSpan(start: 1, end: 1.95), TimeSpan(start: 2.25, end: 3)]))
        let unheard = CutPieces.tidied(cuts, in: timeline, silences: [nil: silences])
        #expect(close(spans(unheard), [TimeSpan(start: 1, end: 2.2), TimeSpan(start: 2.2, end: 3)]))
    }

    /// The cuts the 15 Pro made in a video in parts (19/12/2026), before a pause at a recording's edge ran to it: the two 0.12 s
    /// pieces at the join (the first part's end, the second's start) were silent, so they go; the rest stays as it was.
    @Test func theMeasuredPartsKeepNoPiece() {
        let second = UUID()
        var timeline = EditTimeline(sourceDuration: 10)
        timeline.insertClip(source: second, duration: 10.466_666)
        let cuts = [
            pause(5.53, 6.17), pause(8.82, 9.88),
            pause(0.12, 0.73, source: second), pause(4.38, 5.07, source: second), pause(9.62, 10.466_666, source: second),
        ]
        let silences: [UUID?: [TimeSpan]] = [
            nil: [TimeSpan(start: 0, end: 1.85), TimeSpan(start: 5.35, end: 6.35), TimeSpan(start: 8.7, end: 10)],
            second: [TimeSpan(start: 0, end: 0.85), TimeSpan(start: 4.2, end: 5.25), TimeSpan(start: 9.5, end: 10.5)],
        ]
        let tidied = CutPieces.tidied(cuts, in: timeline, silences: silences)
        #expect(close(spans(tidied), [
            TimeSpan(start: 5.53, end: 6.17), TimeSpan(start: 8.82, end: 10),
            TimeSpan(start: 0, end: 0.73), TimeSpan(start: 4.38, end: 5.07), TimeSpan(start: 9.62, end: 10.466_666),
        ]))
        var cut = timeline
        cut.remove(tidied)
        #expect(cut.segments.count == 4)
        #expect(cut.segments.allSatisfy { $0.sourceLength >= CutPieces.minimumPiece })
    }
}
