//
//  PauseGapTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// "Gap left" (D8): Natural is the cut every pause had before; Tight and Relaxed move both ends by the same amount; a pause
/// shorter than the gap isn't cut (never made longer); what was removed stays as it was cut. A silence heard from a recording's
/// start, or to its end, is cut to that edge: no sliver of the breath is left there to play alone.
@Suite("Pause gap")
struct PauseGapTests {
    /// A 1.2 s silence from 4.0 to 5.2 s, as the detector reports it (its padding kept on each side).
    private let pause = CleanUpSuggestion(
        kind: .pause, span: TimeSpan(start: 4.0 + SilenceDetector.padding, end: 5.2 - SilenceDetector.padding), confidence: 0.9
    )

    @Test func theThreeGaps() {
        #expect(PauseGap.tight.seconds == 0.12)
        #expect(PauseGap.natural.seconds == 0.24)
        #expect(PauseGap.relaxed.seconds == 0.40)
        #expect(PauseGap.allCases.map(\.rawValue) == ["tight", "natural", "relaxed"])
    }

    @Test func naturalIsTodaysCut() {
        #expect(pause.cut(leaving: .natural) == pause.span)
    }

    @Test func eachGapLeavesItsSilenceHalfOnEachSide() throws {
        for gap in PauseGap.allCases {
            let cut = try #require(pause.cut(leaving: gap))
            let left = (cut.start - pause.heardSilence.start) + (pause.heardSilence.end - cut.end)
            #expect(abs(left - gap.seconds) < 0.000_1)
            #expect(abs((cut.start - pause.heardSilence.start) - (pause.heardSilence.end - cut.end)) < 0.000_1)
        }
    }

    @Test func aPauseShorterThanTheGapIsNotCut() {
        // 0.45 s of silence: Relaxed would leave 0.40 and cut 0.05, under the minimum.
        let short = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 1.12, end: 1.33), confidence: 0.5)
        #expect(short.cut(leaving: .relaxed) == nil)
        #expect(short.cut(leaving: .tight) != nil)
    }

    @Test func theEndOfTheRecordingIsNeverPassed() throws {
        let last = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 20.72, end: 21.6), confidence: 0.9)
        let cut = try #require(last.cut(leaving: .tight, recordingLength: 21.6))
        #expect(cut.end <= 21.6)
    }

    // MARK: - The edges of the recording

    /// The shapes of a video in parts recorded on the 15 Pro (19/12/2026): its second part (10.47 s) opened on 0.85 s of silence,
    /// its first (10.0 s) ended on 1.3 s of it. Each cut left the detector's padding, 0.12 s, which outlasts the timeline's shortest
    /// clip: two 0.12 s pieces played at the join between the parts, three cuts in 8 frames.
    @Test func aSilenceFromTheRecordingsStartIsCutFromIt() throws {
        let opening = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 0.12, end: 0.73), confidence: 0.95)
        for gap in PauseGap.allCases {
            let cut = try #require(opening.cut(leaving: gap, recordingLength: 10.466_666))
            #expect(cut.start == 0, "\(gap)")
        }
        #expect(opening.cut(leaving: .natural, recordingLength: 10.466_666) == TimeSpan(start: 0, end: 0.73))
    }

    @Test func aSilenceToTheRecordingsEndIsCutToIt() throws {
        let ending = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 8.82, end: 9.88), confidence: 0.95)
        // Its readings ran 0.03 s past the video, as a recording's last reading can.
        let past = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 9.62, end: 10.38), confidence: 0.95)
        for gap in PauseGap.allCases {
            #expect(try #require(ending.cut(leaving: gap, recordingLength: 10)).end == 10, "\(gap)")
            #expect(try #require(past.cut(leaving: gap, recordingLength: 10.466_666)).end == 10.466_666, "\(gap)")
        }
        #expect(ending.cut(leaving: .natural, recordingLength: 10) == TimeSpan(start: 8.82, end: 10))
    }

    /// A clip silent from edge to edge (something shown without a word) has no pause to cut: it was left as two 0.12 s pieces.
    @Test func aRecordingSilentAllThroughIsNotCut() {
        let all = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 0.12, end: 9.88), confidence: 0.95)
        for gap in PauseGap.allCases { #expect(all.cut(leaving: gap, recordingLength: 10) == nil, "\(gap)") }
    }

    /// No word before a pause (or after it) isn't silence: a laugh or a clap there keeps its breath, and the cut is what it was
    /// without words known.
    @Test func aSoundThatIsNoWordKeepsItsBreath() throws {
        let afterALaugh = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 1.12, end: 2.9), confidence: 0.95)
        let beforeAClap = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 12.12, end: 14.88), confidence: 0.95)
        for (plain, words) in [
            (afterALaugh, TimeSpan(start: 0, end: 3.02)), (beforeAClap, TimeSpan(start: 12, end: CleanUpSuggestion.noWordAfter)),
            // A first word timed too early, a last one too late: the cut follows the silence as heard.
            (afterALaugh, TimeSpan(start: 0, end: 2.4)), (beforeAClap, TimeSpan(start: 12.6, end: CleanUpSuggestion.noWordAfter)),
        ] {
            var known = plain
            known.wordsAround = words
            for length in [nil, 20] as [TimeInterval?] {
                for gap in PauseGap.allCases {
                    #expect(known.cut(leaving: gap, recordingLength: length) == plain.cut(leaving: gap, recordingLength: length), "\(gap)")
                }
                #expect(try #require(known.cut(leaving: .natural, recordingLength: length)) == plain.span)
            }
        }
    }

    /// The two pauses between that video's sentences, as the 15 Pro cut them (words heard on each side, a sentence before):
    /// the same cuts, with the recording's length or without it.
    @Test func aPauseInTheMiddleIsCutAsBefore() throws {
        var first = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 5.47, end: 6.23), confidence: 0.95)
        first.wordsAround = TimeSpan(start: 5.43, end: 6.3)
        first.stop = .sentence
        var second = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 4.32, end: 5.13), confidence: 0.95)
        second.wordsAround = TimeSpan(start: 4.26, end: 5.22)
        second.stop = .sentence
        let natural = [
            try #require(first.cut(leaving: .natural, recordingLength: 10)),
            try #require(second.cut(leaving: .natural, recordingLength: 10.466_666)),
        ]
        #expect(abs(natural[0].start - 5.53) < 0.000_1 && abs(natural[0].end - 6.17) < 0.000_1)
        #expect(abs(natural[1].start - 4.38) < 0.000_1 && abs(natural[1].end - 5.07) < 0.000_1)
        for gap in PauseGap.allCases {
            #expect(first.cut(leaving: gap, recordingLength: 10) == first.cut(leaving: gap))
            #expect(pause.cut(leaving: gap, recordingLength: 21.6) == pause.cut(leaving: gap))
        }
    }

    /// A word that ends or starts near an edge keeps its sound and its breath: heard in the loudness (the silence starts a reading
    /// or two in) or only in the words (`wordsAround`), at every gap.
    @Test func aWordNearTheEdgeIsNeverCut() throws {
        let padding = SilenceDetector.padding
        // Sound in the first reading; a word to 0.1 s; a word heard to 0.1 s where the loudness was already low.
        var heardBefore = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: padding, end: 1), confidence: 0.95)
        heardBefore.wordsAround = TimeSpan(start: 0.1, end: 1.2)
        let starts: [(CleanUpSuggestion, TimeInterval)] = [
            (CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 0.05 + padding, end: 1), confidence: 0.95), 0.05),
            (CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 0.1 + padding, end: 1), confidence: 0.95), 0.1),
            (heardBefore, 0.1),
        ]
        var heardAfter = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 8, end: 10 - padding), confidence: 0.95)
        heardAfter.wordsAround = TimeSpan(start: 7.8, end: 9.9)
        let ends: [(CleanUpSuggestion, TimeInterval)] = [
            (CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 8, end: 9.95 - padding), confidence: 0.95), 9.95),
            (CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 8, end: 9.9 - padding), confidence: 0.95), 9.9),
            (heardAfter, 9.9),
        ]
        for gap in PauseGap.allCases {
            for (suggestion, soundEnds) in starts {
                #expect(try #require(suggestion.cut(leaving: gap, recordingLength: 10)).start >= soundEnds, "\(gap)")
            }
            for (suggestion, soundStarts) in ends {
                #expect(try #require(suggestion.cut(leaving: gap, recordingLength: 10)).end <= soundStarts, "\(gap)")
            }
        }
    }

    @Test func whatWasRemovedStaysAsItWasCut() {
        var removed = pause
        removed.status = .removed
        removed.removedSpan = pause.cut(leaving: .tight)
        #expect(removed.cut(leaving: .relaxed) == pause.cut(leaving: .tight))
    }

    @Test func wordsAreCutAsHeard() {
        let filler = CleanUpSuggestion(kind: .filler, span: TimeSpan(start: 2, end: 2.3), text: "um", confidence: 0.9)
        #expect(filler.cut(leaving: .tight) == filler.span)
        #expect(filler.cut(leaving: .relaxed) == filler.span)
    }

    @Test func anUnknownGapReadsAsNatural() throws {
        let json = #"{"pauseGap": "enormous"}"#
        struct Holder: Decodable { let pauseGap: PauseGap }
        #expect(try JSONDecoder().decode(Holder.self, from: Data(json.utf8)).pauseGap == .natural)
    }
}
