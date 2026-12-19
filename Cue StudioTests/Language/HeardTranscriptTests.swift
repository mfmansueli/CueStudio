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

    /// The new recognizer, a person reading (en-US FLEURS on the iPhone 15 Pro, 18/12/2026, device-…-20261218-222214): its words still
    /// being said come as one piece from the sentence's start, and the piece's end runs about 0.6 s past the last word said. ⤒ at
    /// 5.29 s; the next results (ending 5.89 and 5.91 s) add "in the West could", all said before the tap (the final timed them
    /// 4.44-5.16 s). By the share of time one of them was kept each time, "the" alone reached the tracker, and the text ran back
    /// to word 4 before the creator read anything.
    @Test func wordsAddedJustAfterTheCutWereSaidBeforeIt() {
        var transcript = HeardTranscript(use: .following)
        let before = "However, due to the slow communication channels, styles"
        _ = transcript.heard([piece(before, 0, 4.93)], isFinal: false, epoch: 3, cutoff: 0)
        for (more, end) in [(" in", 5.89), (" in the", 5.89), (" in the West", 5.89), (" in the West could", 5.91)] {
            #expect(transcript.heard([piece(before + more, 0, end)], isFinal: false, epoch: 4, cutoff: 5.29).isEmpty)
        }
        let final = zip(["However,", " due", " to", " the", " slow", " communication", " channels,", " styles", " in", " the", " West", " could..."],
                        [0.48, 1.26, 1.74, 2.04, 2.16, 2.28, 2.94, 3.90, 4.44, 4.92, 4.98, 5.16]).map { piece($0, $1, $1 + 0.3) }
        // The word said across the tap goes with its middle ("could", as on the device); none of the words before it comes back.
        let afterFinal = transcript.heard(final, isFinal: true, epoch: 4, cutoff: 5.29)
        #expect(!afterFinal.split(separator: " ").contains { ["in", "the", "West"].contains($0) })
        #expect(transcript.heard([piece(" However", 7.80, 8.87)], isFinal: false, epoch: 4, cutoff: 5.29).hasSuffix("However"))
    }

    /// Read at the new place right after the tap: a piece that began after the cut is the creator's, however soon it ends.
    @Test func aPieceStartedAfterTheCutIsKeptEvenWhenItEndsSoonAfter() {
        var transcript = HeardTranscript(use: .following)
        _ = transcript.heard([piece("styles in the West", 3.9, 5.2)], isFinal: false, epoch: 3, cutoff: 0)
        #expect(transcript.heard([piece("However", 5.4, 5.79)], isFinal: false, epoch: 4, cutoff: 5.29) == "However")
        #expect(transcript.heard([piece("However, due", 5.4, 6.3)], isFinal: false, epoch: 4, cutoff: 5.29) == "However, due")
    }

    /// Read again right after the tap, in the same piece: the words reported a second after the cut are the creator's.
    @Test func wordsReadAfterTheCutInTheSamePieceStay() {
        var transcript = HeardTranscript(use: .following)
        let before = "However, due to the slow communication"
        _ = transcript.heard([piece(before, 7.8, 14.2)], isFinal: false, epoch: 4, cutoff: 0)
        #expect(transcript.heard([piece(before + ", However", 7.8, 15.51)], isFinal: false, epoch: 5, cutoff: 14.51) == "However")
        #expect(transcript.heard([piece(before + ", However, due", 7.8, 16.47)], isFinal: false, epoch: 5, cutoff: 14.51) == "However, due")
    }

    /// With nothing heard of it before the jump, the share of time before the cut says how many words go.
    @Test func aPieceAcrossTheCutDropsItsShareOfTimeBeforeIt() {
        var transcript = HeardTranscript(use: .dictation)
        #expect(transcript.heard([piece("a b c d e f g h", 10, 18)], isFinal: false, epoch: 1, cutoff: 14) == "e f g h")
        #expect(transcript.heard([piece("a b c d", 10, 14)], isFinal: false, epoch: 1, cutoff: 14).isEmpty)
    }

    /// pt-BR on the iPhone 18 Pro Max (device-000081600014398611100036-20261219-084454): Selfie ⇄ Studio at 52.97 s, the reading of
    /// the top from about 53.5 s, and the recognizer timed its piece from 49.26 s, the end of the reading before (the voice there:
    /// the rig's 4 s of quiet after it, and half a second before the first word). By time half the piece went, "O design" with it,
    /// and the text found the voice 3 s late. By the voice heard, all of it was said after the cut.
    @Test func aPieceTimedFromQuietBeforeTheCutKeepsItsWordsAfterIt() {
        var transcript = HeardTranscript(use: .following)
        var voice = VoicedStretches()
        voice.hear(level: 0.1, from: 47.0, to: 49.4)
        voice.hear(level: 0, from: 49.4, to: 53.5)
        voice.hear(level: 0.1, from: 53.5, to: 54.81)
        #expect(transcript.heard([piece("O", 49.26, 54.81)], isFinal: false, epoch: 22, cutoff: 52.97, voice: voice) == "O")
        voice.hear(level: 0.1, from: 54.81, to: 56.71)
        let said = transcript.heard([piece("O design inter", 49.26, 56.71)], isFinal: false, epoch: 22, cutoff: 52.97, voice: voice)
        #expect(said == "O design inter")
    }

    /// The voice heard right up to the cut and on after it: the words go by the share of voice, as they did by time.
    @Test func aPieceVoicedAcrossTheCutDropsItsShareOfVoiceBeforeIt() {
        var transcript = HeardTranscript(use: .dictation)
        var voice = VoicedStretches()
        voice.hear(level: 0.1, from: 14, to: 22)
        let across = piece("one two three four five six seven eight", 14, 22.5)
        #expect(transcript.heard([across], isFinal: false, epoch: 1, cutoff: 20.4, voice: voice) == "seven eight")
    }

    /// Too little voice to say where the words were (a soft voice, or none measured): the share is by time, as without it.
    @Test func withTooLittleVoiceThePieceGoesByTime() {
        var transcript = HeardTranscript(use: .dictation)
        var voice = VoicedStretches()
        voice.hear(level: 0.1, from: 17.9, to: 18)
        #expect(transcript.heard([piece("a b c d e f g h", 10, 18)], isFinal: false, epoch: 1, cutoff: 14, voice: voice) == "e f g h")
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
