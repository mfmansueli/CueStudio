//
//  SpokenLanguageIdentifierTests.swift
//  Cue StudioTests
//

import AVFAudio
import Foundation
import Synchronization
import Testing
@testable import Cue_Studio

/// Which likely language a take is spoken in: the one its recognizer understood best (the scores are the ones measured on an iPhone
/// 15 Pro, `SpokenLanguageJudge`), the first keeping a near tie; one nobody understood is asked about, and nothing is decided
/// without speech.
@Suite("SpokenLanguageIdentifier")
struct SpokenLanguageIdentifierTests {
    private func score(_ confidence: Double, _ words: Int = 25) -> SpokenLanguageScore {
        SpokenLanguageScore(confidence: confidence, words: words)
    }

    /// An English recording on an iPhone in Portuguese.
    @Test func theLanguageUnderstoodBestWins() {
        let scores = [CueLanguage.portugueseBrazil: score(0.83), .spanish: score(0.95), .english: score(0.98)]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == .english)
        // A Portuguese take: English and Spanish understood it far less.
        let take = [CueLanguage.portugueseBrazil: score(0.96), .english: score(0.16), .spanish: score(0.64)]
        #expect(SpokenLanguageJudge.transcribed(take, first: .english) == .portugueseBrazil)
    }

    /// French on an iPhone without the French model: Spanish understood it best, but not well enough to replace the first.
    @Test func aLanguageUnderstoodPoorlyNeverReplacesTheFirst() {
        let scores = [CueLanguage.portugueseBrazil: score(0.57), .english: score(0.28), .spanish: score(0.75)]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == nil)
    }

    /// A Hindi reading on an iPhone in Portuguese: just under `minimumConfidence`, but far ahead of every other language.
    @Test func aClearWinnerUnderstoodWellWins() {
        let scores = [
            CueLanguage.portugueseBrazil: score(0.31, 2), .english: score(0.26, 21), .spanish: score(0.38, 1), .hindi: score(0.849, 23),
        ]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == .hindi)
        // Close to another language isn't clear.
        let close = [CueLanguage.portugueseBrazil: score(0.57), .english: score(0.6), .spanish: score(0.82)]
        #expect(SpokenLanguageJudge.transcribed(close, first: .portugueseBrazil) == nil)
    }

    /// An English reading on an iPhone in Portuguese: Spanish understood it a hair better, but wrote it in English.
    @Test func aLanguageThatWroteAnotherDropsOut() {
        let scores = [
            CueLanguage.portugueseBrazil: SpokenLanguageScore(confidence: 0.82, words: 15, writtenIn: .english),
            .english: SpokenLanguageScore(confidence: 0.91, words: 14, writtenIn: .english),
            .spanish: SpokenLanguageScore(confidence: 0.92, words: 15, writtenIn: .english),
        ]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == .english)
        // Spanish read by Portuguese's recognizer as Portuguese-ish: both wrote their own, the better understood wins.
        let spanish = [
            CueLanguage.portugueseBrazil: SpokenLanguageScore(confidence: 0.76, words: 27, writtenIn: .portugueseBrazil),
            .english: SpokenLanguageScore(confidence: 0.33, words: 25, writtenIn: .spanish),
            .spanish: SpokenLanguageScore(confidence: 0.95, words: 30, writtenIn: .spanish),
        ]
        #expect(SpokenLanguageJudge.transcribed(spanish, first: .portugueseBrazil) == .spanish)
    }

    /// The creator's own variant among the candidates: its recognizer writes the language (Natural Language never names a region),
    /// and that is its own writing, so European Portuguese can win.
    @Test func aVariantWritingItsLanguageIsItsOwnWriting() {
        let scores = [
            CueLanguage.english: SpokenLanguageScore(confidence: 0.5, words: 12, writtenIn: .english),
            .portuguesePortugal: SpokenLanguageScore(confidence: 0.93, words: 20, writtenIn: .portugueseBrazil),
        ]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .english) == .portuguesePortugal)
        let british = [
            CueLanguage.englishUK: SpokenLanguageScore(confidence: 0.9, words: 20, writtenIn: .english),
            .portugueseBrazil: SpokenLanguageScore(confidence: 0.88, words: 18, writtenIn: .english),
        ]
        #expect(SpokenLanguageJudge.transcribed(british, first: .portugueseBrazil) == .englishUK)
    }

    /// A Hindi reading: English's recognizer wrote what Natural Language reads as German, Hindi's can't be read (Latin letters),
    /// and Hindi is still found.
    @Test func aRecognizerWhoseWritingCantBeReadStays() {
        let scores = [
            CueLanguage.portugueseBrazil: SpokenLanguageScore(confidence: 0.31, words: 2, writtenIn: .vietnamese),
            .english: SpokenLanguageScore(confidence: 0.26, words: 21, writtenIn: .german),
            .hindi: SpokenLanguageScore(confidence: 0.849, words: 23, writtenIn: nil),
        ]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == .hindi)
    }

    /// Italian on an iPhone without Italian: every recognizer wrote Italian, so none of them is the language spoken.
    @Test func noneWritingItsOwnLanguageChangesNothing() {
        let scores = [
            CueLanguage.portugueseBrazil: SpokenLanguageScore(confidence: 0.7, words: 20, writtenIn: .italian),
            .english: SpokenLanguageScore(confidence: 0.4, words: 18, writtenIn: .italian),
            .spanish: SpokenLanguageScore(confidence: 0.89, words: 20, writtenIn: .italian),
        ]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == nil)
    }

    /// What the recognizers wrote on an iPhone: Spanish's for an English reading, Hindi's for a Hindi one (in Latin letters), and
    /// Hindi in its own letters.
    @Test func whatARecognizerWroteIsReadForItsLanguage() {
        let english = "The Northern, Mariana's emergency management office, said there were no damages reported in the nation."
        #expect(RecognizerLanguageListener.writtenIn(english, heardIn: .spanish) == .english)
        let romanized = "apni sarkar ke Alawa anya desho ki sarkaron ki salaah le sakte hain halanki Unki salaah unke nagrikon ko dhyan mein"
        #expect(RecognizerLanguageListener.writtenIn(romanized, heardIn: .hindi) == nil)
        #expect(RecognizerLanguageListener.writtenIn("अपनी सरकार के अलावा आप अन्य देशों की सरकारों की सलाह ले सकते हैं", heardIn: .hindi) == .hindi)
    }

    @Test func theFirstKeepsANearTie() {
        let scores = [CueLanguage.spanish: score(0.97), .english: score(0.98)]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .spanish) == .spanish)
    }

    /// A Japanese recording: Portuguese and Spanish heard nothing, English a few commas.
    @Test func aLanguageThatHeardAlmostNothingDoesntCount() {
        let scores = [CueLanguage.portugueseBrazil: score(0, 0), .spanish: score(0, 0), .english: score(0.02, 16), .japanese: score(0.95, 56)]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .portugueseBrazil) == .japanese)
        #expect(SpokenLanguageJudge.transcribed([.english: score(0.9, 2), .spanish: score(0.8, 1)], first: .english) == nil)
    }

    /// What Hindi's, Japanese's and Arabic's recognizers write for an English reading: English in Latin letters, with a confidence
    /// as high as English's own.
    @Test func latinLettersFromARecognizerOfAnotherWritingAreAnotherLanguage() {
        let english = "The Northern Marianas emergency management office said there were no damages reported in the nation"
        #expect(RecognizerLanguageListener.writtenIn(english, heardIn: .hindi) == .english)
        #expect(RecognizerLanguageListener.writtenIn(english, heardIn: .japanese) == .english)
        #expect(RecognizerLanguageListener.writtenIn(english, heardIn: .arabic) == .english)
        // A brand or two in a sentence of its own.
        #expect(RecognizerLanguageListener.writtenIn("今日は iPhone で動画を撮ってすぐに投稿します", heardIn: .japanese) == .japanese)
        // Hindi with English words, as creators speak it.
        #expect(RecognizerLanguageListener.writtenIn("aaj main aapko batane wala hoon ki apna video kaise edit karna hai", heardIn: .hindi) == nil)
    }

    /// Dictation rates whole phrases, so its words are counted in what it wrote, also where nothing separates them.
    @Test func wordsHeardByDictationAreCountedInItsWriting() {
        let thai = RecognizerLanguageListener.score(
            .init(text: "วันนี้ผมจะมาสอนทุกคนตัดต่อวิดีโอง่าย ๆ ในไม่กี่นาที", confidences: [0.7]), language: .thai, engine: .dictation
        )
        #expect((thai?.words ?? 0) >= SpokenLanguageJudge.minimumWords)
        // Only commas: nothing was heard.
        #expect(RecognizerLanguageListener.score(.init(text: ", , ,", confidences: [0.2]), language: .turkish, engine: .dictation)?.words == 0)
        // Words nobody rated can't be judged, except Indonesian's, which never are.
        #expect(RecognizerLanguageListener.score(.init(text: "bir iki üç dört"), language: .turkish, engine: .dictation) == nil)
        #expect(RecognizerLanguageListener.score(.init(text: "hari ini saya mau cerita"), language: .indonesian, engine: .dictation)?.words == 5)
    }

    // MARK: - Dictation's languages

    private func dictated(_ confidence: Double, _ language: CueLanguage, _ words: Int = 20) -> SpokenLanguageScore {
        SpokenLanguageScore(confidence: confidence, words: words, writtenIn: language, engine: .dictation)
    }

    /// A Turkish take on an iPhone in English that lists Turkish second (the report of 16/12/2026): English made nonsense of it, and
    /// nobody asked Turkish's dictation.
    @Test func aTurkishTakeIsFoundOnAnIPhoneInEnglish() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.31), .turkish: dictated(0.78, .turkish)])
        #expect(try await finding(listener, among: [.english, .turkish]) == .spoken(.turkish))
        #expect(listener.calls.map(\.0) == [.english, .turkish])
        #expect(listener.calls.map(\.1) == [true, false])
    }

    /// The same take where the iPhone lists only English: nobody here understood it, so the creator is asked, after a stretch
    /// further on was heard too.
    @Test func aTakeNobodyUnderstoodIsAskedAbout() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.31)])
        let take = try longTake()
        defer { try? FileManager.default.removeItem(at: take) }
        #expect(try await finding(listener, in: take, among: [.english]) == .notUnderstood)
        #expect(listener.stretches == 2)
        // A take too short to have another stretch: asked after the one.
        let short = FakeSpokenLanguageListener([.english: score(0.31)])
        #expect(try await finding(short, among: [.english]) == .notUnderstood)
        #expect(short.stretches == 1)
    }

    /// Spanish on an iPhone in English only (Common Voice, 17/12/2026): English's recognizer wrote Spanish at 0.63, over the line where
    /// it would be nonsense. The creator is asked rather than given English captions; English that wrote English as well as its own speakers is kept.
    @Test func aTakeTheFirstWroteInAnotherLanguageIsAskedAbout() async throws {
        let spanish = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.63, words: 12, writtenIn: .spanish)])
        #expect(try await finding(spanish, among: [.english]) == .notUnderstood)
        let english = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.73, words: 12, writtenIn: .english)])
        #expect(try await finding(english, among: [.english]) == .unsure)
        // Too few words to tell what they were written in: kept when heard well.
        let short = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.9, words: 2, writtenIn: .portugueseBrazil)])
        #expect(try await finding(short, among: [.english]) == .unsure)
        // Never a reason for another language to win: Portuguese and English both wrote Spanish, and the creator is asked.
        let both = FakeSpokenLanguageListener([
            .portugueseBrazil: SpokenLanguageScore(confidence: 0.6, words: 12, writtenIn: .spanish),
            .english: SpokenLanguageScore(confidence: 0.63, words: 12, writtenIn: .spanish),
        ])
        #expect(try await finding(both, among: [.portugueseBrazil, .english]) == .notUnderstood)
    }

    /// Japanese and Korean readings on an iPhone in English (Common Voice, 18/12/2026): English's recognizer wrote nothing, or two
    /// words it was unsure of, while Korean's understood them. Asked about, never captioned in English; a couple of words heard well
    /// are kept.
    @Test func aTakeTheFirstHeardAlmostNothingOfIsAskedAbout() async throws {
        let nothing = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0, words: 0)])
        #expect(try await finding(nothing, among: [.english]) == .notUnderstood)
        let unsure = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.13, words: 2)])
        #expect(try await finding(unsure, among: [.english]) == .notUnderstood)
        let korean = FakeSpokenLanguageListener([
            .english: SpokenLanguageScore(confidence: 0.38, words: 2, writtenIn: .english),
            .korean: SpokenLanguageScore(confidence: 0.97, words: 2, writtenIn: .korean),
        ])
        #expect(try await finding(korean, among: [.english, .korean]) == .notUnderstood)
        let hello = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.9, words: 2, writtenIn: .english)])
        #expect(try await finding(hello, among: [.english]) == .unsure)
        // Dictation's languages by their own scale; Indonesian's, which rates no words, only when it wrote none.
        #expect(SpokenLanguageJudge.heardAlmostNothing(dictated(0.1, .turkish, 2), in: .turkish))
        #expect(!SpokenLanguageJudge.heardAlmostNothing(dictated(0.6, .turkish, 2), in: .turkish))
        #expect(!SpokenLanguageJudge.heardAlmostNothing(dictated(0, .indonesian, 2), in: .indonesian))
        #expect(SpokenLanguageJudge.heardAlmostNothing(dictated(0, .indonesian, 0), in: .indonesian))
    }

    /// English wrote English for people speaking another language on an iPhone in English only, under what English speakers get
    /// (Arabic at 0.66, six words; Hindi at 0.69 in letters it can't read; a Hindi "hi" at 0.80), and Portuguese wrote Portuguese
    /// for English at 0.69 (Common Voice on the iPhone 15 Pro, 18/12/2026): asked about, where they were captioned in English.
    @Test func whatTheFirstUnderstoodLessThanItsOwnSpeakersIsAskedAbout() async throws {
        let arabic = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.66, words: 6, writtenIn: .english)])
        #expect(try await finding(arabic, among: [.english]) == .notUnderstood)
        let hindi = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.69, words: 6)])
        #expect(try await finding(hindi, among: [.english]) == .notUnderstood)
        let hello = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.8, words: 2, writtenIn: .english)])
        #expect(try await finding(hello, among: [.english]) == .notUnderstood)
        let english = FakeSpokenLanguageListener([.portugueseBrazil: SpokenLanguageScore(confidence: 0.69, words: 9, writtenIn: .portugueseBrazil)])
        #expect(try await finding(english, among: [.portugueseBrazil]) == .notUnderstood)
        // English speakers in a noisy room, or a clear "hi", keep English; other languages keep `foreign`.
        let noisy = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.73, words: 10, writtenIn: .english)])
        #expect(try await finding(noisy, among: [.english]) == .unsure)
        let hi = FakeSpokenLanguageListener([.english: SpokenLanguageScore(confidence: 0.94, words: 2, writtenIn: .english)])
        #expect(try await finding(hi, among: [.english]) == .unsure)
        let german = FakeSpokenLanguageListener([.german: SpokenLanguageScore(confidence: 0.6, words: 9, writtenIn: .german)])
        #expect(try await finding(german, among: [.german]) == .unsure)
    }

    /// Norwegian's dictation, sure of three words, wrote them as Danish or Dutch for 4 of 20 Norwegian speakers on an iPhone in
    /// Norwegian: they keep Norwegian. Norwegian heard almost nothing still asks.
    @Test func norwegianWrittenAsANeighbourIsntAskedAbout() async throws {
        let danish = SpokenLanguageScore(confidence: 0.99, words: 3, writtenIn: .danish, engine: .dictation)
        #expect(try await finding(FakeSpokenLanguageListener([.norwegian: danish]), among: [.norwegian]) == .unsure)
        let dutch = SpokenLanguageScore(confidence: 0.85, words: 3, writtenIn: .dutch, engine: .dictation)
        #expect(!SpokenLanguageJudge.asks(about: dutch, in: .norwegian))
        // Never a reason to win, nor for Swedish or Danish, nor with more words.
        #expect(!SpokenLanguageJudge.hasUnderstood(danish, in: .norwegian))
        #expect(SpokenLanguageJudge.asks(about: SpokenLanguageScore(confidence: 0.99, words: 3, writtenIn: .norwegian, engine: .dictation), in: .swedish))
        #expect(SpokenLanguageJudge.asks(about: SpokenLanguageScore(confidence: 0.99, words: 8, writtenIn: .danish, engine: .dictation), in: .norwegian))
        let nothing = SpokenLanguageScore(confidence: 0.14, words: 1, writtenIn: .danish, engine: .dictation)
        #expect(try await finding(FakeSpokenLanguageListener([.norwegian: nothing]), among: [.norwegian]) == .notUnderstood)
    }

    /// Readings recorded quietly (the loudest moment at -53 and -46 dBFS, the room at -120 and -88) are heard for their language;
    /// recordings of nothing still aren't, and a take at a usual level is told from its room as captions tell it.
    @Test func quietSpeechIsHeardForItsLanguage() {
        let interval = 0.05
        func take(room: Float, speech: [Float]) -> [Float] { Array(repeating: room, count: 40) + speech + Array(repeating: room, count: 40) }
        let quiet = take(room: -120, speech: (0..<60).map { $0 % 3 == 0 ? -53.4 : -60.6 })
        #expect(TranscriptTimingCheck.spokenSpan(levels: quiet, interval: interval) == nil)
        let span = TranscriptTimingCheck.spokenSpan(levels: quiet, interval: interval, threshold: SpokenLanguageIdentifier.speechLevel(for: quiet))
        #expect(abs((span?.start ?? 0) - 2) < 0.01 && abs((span?.end ?? 0) - 5) < 0.01)
        let softer = take(room: -87.6, speech: (0..<60).map { $0 % 3 == 0 ? -46.1 : -50.7 })
        #expect(TranscriptTimingCheck.spokenSpan(levels: softer, interval: interval, threshold: SpokenLanguageIdentifier.speechLevel(for: softer)) != nil)
        // Never under -65 dBFS, and only 20 dB over the room.
        let hum = take(room: -120, speech: Array(repeating: -71, count: 60))
        #expect(SpokenLanguageIdentifier.speechLevel(for: hum) == -65)
        #expect(TranscriptTimingCheck.spokenSpan(levels: hum, interval: interval, threshold: SpokenLanguageIdentifier.speechLevel(for: hum)) == nil)
        let silence = take(room: -120, speech: Array(repeating: -106, count: 60))
        #expect(SpokenLanguageIdentifier.speechLevel(for: silence) == TranscriptTimingCheck.level(for: silence))
        let usual = take(room: -60, speech: Array(repeating: -20, count: 60))
        #expect(SpokenLanguageIdentifier.speechLevel(for: usual) == TranscriptTimingCheck.level(for: usual))
    }

    /// It opens with a song or a guest in another language and goes on in the creator's.
    @Test func aStretchFurtherOnDecidesWhereTheStartWasntUnderstood() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.31)], later: [.english: score(0.96)])
        let take = try longTake()
        defer { try? FileManager.default.removeItem(at: take) }
        #expect(try await finding(listener, in: take, among: [.english]) == .spoken(.english))
    }

    /// Worse than its best but not nonsense (wind, a bad microphone): never asked about, heard in the first as before. English's
    /// own readers scored 0.68 or more in the worst background, people talking freely 0.73 or more but for 2 of 27.
    @Test func aNoisyTakeInTheFirstLanguageIsNeverAskedAbout() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.72), .turkish: dictated(0.2, .turkish)])
        #expect(try await finding(listener, among: [.english, .turkish]) == .unsure)
    }

    /// A Turkish creator's Turkish take: nothing else is heard, with English and others listed too.
    @Test func dictationsLanguageUnderstoodNeedsNoOther() async throws {
        let listener = FakeSpokenLanguageListener([.turkish: dictated(0.78, .turkish), .english: score(0.35)])
        #expect(try await finding(listener, among: [.turkish, .english, .german]) == .spoken(.turkish))
        #expect(listener.calls.count == 1)
    }

    /// The other way around: English spoken on an iPhone in Turkish.
    @Test func anEnglishTakeIsFoundOnAnIPhoneInTurkish() async throws {
        let listener = FakeSpokenLanguageListener([.turkish: dictated(0.2, .turkish), .english: score(0.96)])
        #expect(try await finding(listener, among: [.turkish, .english]) == .spoken(.english))
    }

    /// Norwegian spoken where Swedish comes first: both write it, Norwegian understands it better.
    @Test func neighbouringLanguagesAreHeardInBoth() async throws {
        let listener = FakeSpokenLanguageListener([.swedish: dictated(0.52, .swedish), .norwegian: dictated(0.66, .norwegian)])
        #expect(try await finding(listener, among: [.swedish, .norwegian]) == .spoken(.norwegian))
        // A near tie stays with the first.
        let tie = FakeSpokenLanguageListener([.swedish: dictated(0.52, .swedish), .norwegian: dictated(0.54, .norwegian)])
        #expect(try await finding(tie, among: [.swedish, .norwegian]) == .spoken(.swedish))
    }

    /// People talking in English with an accent, or just not reading, on an iPhone in Portuguese: rated under `minimumConfidence`, and
    /// Portuguese's recognizer wrote English too (as measured on Common Voice's spontaneous speech, where 12 of 60 kept Portuguese).
    @Test func englishSpokenFreelyIsFoundWhereTheFirstLanguageWroteItToo() {
        func pair(_ own: (Double, CueLanguage), _ english: Double) -> [CueLanguage: SpokenLanguageScore] {
            [
                .portugueseBrazil: SpokenLanguageScore(confidence: own.0, words: 14, writtenIn: own.1),
                .english: SpokenLanguageScore(confidence: english, words: 16, writtenIn: .english),
            ]
        }
        for (own, english) in [(0.56, 0.77), (0.78, 0.64), (0.73, 0.76), (0.47, 0.56)] {
            #expect(SpokenLanguageJudge.transcribed(pair((own, .english), english), first: .portugueseBrazil) == .english, "\(own) \(english)")
        }
        // Portuguese that wrote Portuguese keeps the take, and English that only guessed never takes it.
        #expect(SpokenLanguageJudge.transcribed(pair((0.58, .portugueseBrazil), 0.65), first: .portugueseBrazil) == nil)
        #expect(SpokenLanguageJudge.transcribed(pair((0.4, .english), 0.45), first: .portugueseBrazil) == nil)
    }

    /// The same on an iPhone in Turkish, whose dictation makes nothing of English.
    @Test func englishSpokenFreelyIsFoundWhereTurkishUnderstoodNothing() async throws {
        let listener = FakeSpokenLanguageListener([.turkish: dictated(0.12, .turkish, 8), .english: score(0.64, 18)])
        #expect(try await finding(listener, among: [.turkish, .english]) == .spoken(.english))
        // German, which this iPhone doesn't list: English reaches 0.55 at most, and the creator is asked.
        let german = FakeSpokenLanguageListener([.turkish: dictated(0.12, .german, 8), .english: score(0.55, 18)])
        #expect(try await finding(german, among: [.turkish, .english]) == .notUnderstood)
        // Turkish understood, with English words in it.
        let own = FakeSpokenLanguageListener([.turkish: dictated(0.6, .turkish), .english: score(0.62, 18)])
        #expect(try await finding(own, among: [.turkish, .english]) == .spoken(.turkish))
    }

    /// People talk at the start and nobody understands them; further on there is only music: still asked about.
    @Test func nothingHeardFurtherOnDoesntSettleTheStart() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.2, 12)], later: [.english: score(0, 0)])
        let take = try longTake()
        defer { try? FileManager.default.removeItem(at: take) }
        #expect(try await finding(listener, in: take, among: [.english]) == .notUnderstood)
    }

    /// The two recognizers rate words on scales of their own: one's 0.62 is never worse than the other's 0.9.
    @Test func theTwoScalesAreNeverCompared() {
        let scores = [CueLanguage.english: SpokenLanguageScore(confidence: 0.4, words: 20, writtenIn: .english), .turkish: dictated(0.6, .turkish)]
        #expect(SpokenLanguageJudge.transcribed(scores, first: .english) == nil)
        #expect(SpokenLanguageJudge.dictated(scores, first: .english) == .turkish)
    }

    // MARK: - Hearing the take

    private func finding(
        _ listener: FakeSpokenLanguageListener, in take: URL? = nil, among candidates: [CueLanguage]
    ) async throws -> SpokenLanguageFinding {
        try await SpokenLanguageIdentifier(listener: listener).finding(in: take ?? TestBundle.url("speech-en-US", "m4a"), among: candidates)
    }

    /// The recording three times over: long enough for a second stretch to be worth hearing.
    private func longTake() throws -> URL {
        let input = try AVAudioFile(forReading: TestBundle.url("speech-en-US", "m4a"))
        let url = URL.temporaryDirectory.appending(path: "long-\(UUID().uuidString).caf")
        let output = try AVAudioFile(forWriting: url, settings: input.processingFormat.settings)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 16_384))
        for _ in 0..<3 {
            input.framePosition = 0
            while try input.readNext(into: buffer, frameCount: 16_384) { try output.write(from: buffer) }
        }
        return url
    }

    @Test func eachLanguageHearsTheSpeechAndOnlyTheFirstMayDownload() async throws {
        let listener = FakeSpokenLanguageListener([.portugueseBrazil: score(0.83), .english: score(0.98), .spanish: score(0.95)])
        #expect(try await finding(listener, among: [.portugueseBrazil, .english, .spanish]) == .spoken(.english))
        #expect(listener.calls.map(\.0) == [.portugueseBrazil, .english, .spanish])
        #expect(listener.calls.map(\.1) == [true, false, false])
    }

    /// A model that isn't here yet (a new iPhone) is downloaded when nobody understood the take without it, saying so.
    @Test func aMissingModelIsDownloadedWhenNobodyUnderstood() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.31), .turkish: dictated(0.78, .turkish)], notHere: [.turkish])
        let downloads = Mutex(0)
        let found = try await SpokenLanguageIdentifier(listener: listener).finding(
            in: TestBundle.url("speech-en-US", "m4a"), among: [.english, .turkish]
        ) { if case .downloading = $0 { downloads.withLock { $0 += 1 } } }
        #expect(found == .spoken(.turkish))
        #expect(listener.calls.map(\.0) == [.english, .turkish, .turkish])
        #expect(listener.calls.map(\.1) == [true, false, true])
        #expect(downloads.withLock { $0 } == 1)
        // Understood by the first: no download for the others.
        let understood = FakeSpokenLanguageListener([.english: score(0.9), .turkish: dictated(0.78, .turkish)], notHere: [.turkish])
        #expect(try await finding(understood, among: [.english, .turkish]) == .spoken(.english))
        #expect(understood.calls.allSatisfy { $0.0 == .english || !$0.1 })
    }

    /// The first can't be judged (no model, no connection): another likely language that understood the take wins; else the take is
    /// heard in the first, as asked.
    @Test func withoutTheFirstTheOthersAreStillHeard() async throws {
        let listener = FakeSpokenLanguageListener([.english: score(0.98)])
        #expect(try await finding(listener, among: [.portugueseBrazil, .english]) == .spoken(.english))
        let poor = FakeSpokenLanguageListener([.english: score(0.4)])
        #expect(try await finding(poor, among: [.portugueseBrazil, .english]) == .unsure)
    }

    /// A language that fails to listen only drops out; captions never fail for it.
    @Test func aLanguageThatFailsToListenDropsOut() async throws {
        let listener = FakeSpokenLanguageListener([.portugueseBrazil: score(0.83), .english: score(0.98)], failing: [.english])
        #expect(try await finding(listener, among: [.portugueseBrazil, .english]) == .spoken(.portugueseBrazil))
        let failingFirst = FakeSpokenLanguageListener([.english: score(0.98)], failing: [.portugueseBrazil])
        #expect(try await finding(failingFirst, among: [.portugueseBrazil, .english]) == .spoken(.english))
    }

    @Test func silenceIsNeverHeard() async throws {
        let silent = URL.temporaryDirectory.appending(path: "silent-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: silent) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000 * 3))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: silent, settings: format.settings).write(from: buffer)
        let listener = FakeSpokenLanguageListener([.english: score(0.98), .spanish: score(0.5)])
        let identifier = SpokenLanguageIdentifier(listener: listener)
        #expect(try await identifier.finding(in: silent, among: [.english, .spanish]) == .unsure)
        #expect(listener.calls.isEmpty)
    }
}
