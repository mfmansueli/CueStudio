//
//  HeardTranscriptTests.swift
//  Cue Studio
//

import Testing
@testable import Cue_Studio

@Suite("HeardTranscript")
struct HeardTranscriptTests {
    private typealias Piece = HeardTranscript.Piece

    private func piece(_ text: String, _ start: Double, _ end: Double) -> Piece {
        Piece(text: text, start: start, end: end)
    }

    @Test func joinsFinalizedTextWithTheWordsStillBeingSaid() {
        var transcript = HeardTranscript(use: .following)
        #expect(transcript.heard([piece("hello world", 0, 1)], isFinal: true, epoch: 0, cutoff: 0) == "hello world")
        #expect(transcript.heard([piece("again", 1.2, 1.5)], isFinal: false, epoch: 0, cutoff: 0) == "hello world again")
        #expect(transcript.finalized == "hello world")
    }

    /// The owner's jump-back: paragraph 2 read up to 10.4 s, ⤒ at 10.6 s, and the recognizer finalizes paragraph 2's last
    /// words after it. They must not reach the tracker, now at the top.
    @Test func aLateResultFromBeforeTheJumpIsLeftOut() {
        var transcript = HeardTranscript(use: .following)
        _ = transcript.heard([piece("segundo parágrafo", 9, 10)], isFinal: false, epoch: 0, cutoff: 0)
        let late = [piece("segundo", 9, 9.5), piece(" parágrafo", 9.5, 10), piece(" termina aqui", 10, 10.4)]
        #expect(transcript.heard(late, isFinal: true, epoch: 1, cutoff: 10.6).isEmpty)
        #expect(transcript.heard([piece("Olá", 11.2, 11.5)], isFinal: false, epoch: 1, cutoff: 10.6) == "Olá")
        #expect(transcript.heard([piece("Olá pessoal", 11.2, 11.9)], isFinal: true, epoch: 1, cutoff: 10.6) == "Olá pessoal")
    }

    @Test func aResultAcrossTheJumpKeepsOnlyWhatWasSaidAfterIt() {
        var transcript = HeardTranscript(use: .following)
        let mixed = [piece("termina aqui", 9.8, 10.4), piece(" Olá", 11, 11.3), piece(" pessoal", 11.3, 11.7)]
        #expect(transcript.heard(mixed, isFinal: false, epoch: 1, cutoff: 10.6) == "Olá pessoal")
    }

    /// A word said while the finger lands goes with the side most of it was said on.
    @Test func aWordAcrossTheCutGoesWithItsMiddle() {
        var transcript = HeardTranscript(use: .following)
        #expect(transcript.heard([piece("quase", 10.4, 10.7)], isFinal: false, epoch: 1, cutoff: 10.6).isEmpty)
        #expect(transcript.heard([piece("depois", 10.5, 10.9)], isFinal: false, epoch: 1, cutoff: 10.6) == "depois")
    }

    /// The old recognizer (dictation) times the words still being said as one piece from where the sentence began, across the cut
    /// (iPad Pro, 18/12/2026: 14.64…23.52 s with the cut at 20.48 s). Its words before the cut go, its words after it stay.
    @Test func onePieceAcrossTheCutKeepsItsWordsAfterIt() {
        var transcript = HeardTranscript(use: .dictation)
        _ = transcript.heard([piece("one two three four five six", 14, 20)], isFinal: false, epoch: 0, cutoff: 0)
        let across = piece("one two three four five six seven eight", 14, 22.5)
        #expect(transcript.heard([across], isFinal: false, epoch: 1, cutoff: 20.4) == "seven eight")
        let more = piece("one two three four five six seven eight nine", 14, 23)
        #expect(transcript.heard([more], isFinal: false, epoch: 1, cutoff: 20.4) == "seven eight nine")
    }

    /// With nothing heard of it before the jump, the share of time before the cut says how many words go.
    @Test func aPieceAcrossTheCutDropsItsShareOfTimeBeforeIt() {
        var transcript = HeardTranscript(use: .dictation)
        #expect(transcript.heard([piece("a b c d e f g h", 10, 18)], isFinal: false, epoch: 1, cutoff: 14) == "e f g h")
        #expect(transcript.heard([piece("a b c d", 10, 14)], isFinal: false, epoch: 1, cutoff: 14).isEmpty)
    }

    /// Thai and Chinese write no spaces between words: the piece is cut by characters.
    @Test func anUnspacedPieceAcrossTheCutIsCutByCharacters() {
        var transcript = HeardTranscript(use: .dictation)
        #expect(transcript.heard([piece("你好世界今天", 0, 6)], isFinal: false, epoch: 1, cutoff: 3) == "界今天")
    }

    @Test func piecesWithoutTimesAreKept() {
        var transcript = HeardTranscript(use: .following)
        let untimed = Piece(text: "no times", start: nil, end: nil)
        #expect(transcript.heard([untimed], isFinal: true, epoch: 1, cutoff: 5) == "no times")
    }

    @Test func aNewDiscardStartsTheTranscriptOver() {
        var transcript = HeardTranscript(use: .following)
        _ = transcript.heard([piece("first take", 0, 1)], isFinal: true, epoch: 0, cutoff: 0)
        #expect(transcript.heard([piece("from the top", 3, 4)], isFinal: true, epoch: 1, cutoff: 2) == "from the top")
        #expect(transcript.heard([piece("and on", 4.2, 4.6)], isFinal: false, epoch: 1, cutoff: 2) == "from the top and on")
    }

    @Test func followingKeepsOnlyTheLatestFinalizedText() {
        var transcript = HeardTranscript(use: .following)
        let long = String(repeating: "palavra ", count: 100)
        let result = transcript.heard([piece(long, 0, 30)], isFinal: true, epoch: 0, cutoff: 0)
        #expect(result.count == SpeechUse.following.transcriptLimit)
    }
}
