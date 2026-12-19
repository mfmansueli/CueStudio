//
//  ScriptSentencesTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// From which word a creator who stopped somewhere goes on, in scripts written with and without spaces, and without punctuation.
@Suite("ScriptSentences")
struct ScriptSentencesTests {
    private let script = ScriptSentences(
        text: "One two three four five six seven eight. Nine ten eleven twelve thirteen. Fourteen fifteen sixteen seventeen.\nA b c d e f g h i j."
    )

    /// QA 19/12/2026: a script that starts with a [cue] line quoted nothing for a take from its top ("“”" in Before you edit).
    @Test func theOpeningOfACueOnlyParagraphIsTheNextSentenceSaid() {
        let cued = ScriptSentences(text: "[head still the whole video]\nDo you know what helped me most? Not picking up the phone.")
        #expect(cued.opening(at: .top) == "Do you know what helped me most?")
        #expect(cued.opening(at: ScriptPlace(paragraph: 1, character: 0)) == "Do you know what helped me most?")
        #expect(script.opening(at: .top) == "One two three four five six seven eight.", "a paragraph with words quotes itself")
    }

    @Test func aStopInsideASentenceGoesBackToItsStart() {
        #expect(script.next(afterStoppingAt: 4, heard: true) == 0)
        #expect(script.next(afterStoppingAt: 10, heard: true) == 8)
        #expect(script.next(afterStoppingAt: 10, heard: false) == 8)
    }

    @Test func aStopAtASentencesEndGoesOnWithTheNext() {
        #expect(script.next(afterStoppingAt: 8, heard: true) == 8)
        #expect(script.next(afterStoppingAt: 17, heard: false) == 17, "the next paragraph")
    }

    /// The last word or two are often recognized after Stop.
    @Test func aSentenceMissingItsLastWordsCountsAsSaid() {
        #expect(script.next(afterStoppingAt: 6, heard: true) == 8)
        #expect(script.next(afterStoppingAt: 11, heard: true) == 13)
        #expect(script.next(afterStoppingAt: 5, heard: true) == 0, "three words weren't heard")
        #expect(script.next(afterStoppingAt: 5, heard: false) == 8, "a scrolled text is only right to a word or two")
        #expect(script.next(afterStoppingAt: 15, heard: true) == 13, "half of a four-word sentence isn't most of it")
    }

    @Test func aTextWithoutPunctuationGoesOnFromTheWordOnceTheSentenceIsLong() {
        let script = ScriptSentences(text: TestData.words(120))
        #expect(script.next(afterStoppingAt: 20, heard: true) == 0)
        #expect(script.next(afterStoppingAt: 60, heard: true) == 60)
    }

    @Test func aFewWordsLeftIsTheWholeScript() {
        #expect(script.count == 27)
        #expect(script.next(afterStoppingAt: 24, heard: true) == 27)
        #expect(script.next(afterStoppingAt: 23, heard: true) == 17)
        #expect(script.next(afterStoppingAt: 21, heard: false) == 27, "scrolled, its last sentence, within a quarter of the script")
        #expect(script.next(afterStoppingAt: 20, heard: false) == 17)
        // Never much of a short script.
        let short = ScriptSentences(text: "Hook line.\n\nBody line.\n\nCall to action.")
        #expect(!short.reachesTheEnd(5, heard: true))
        #expect(short.reachesTheEnd(6, heard: false))
    }

    @Test func aStartWithinReachOfASentenceIsItsStart() {
        #expect(script.start(near: 0) == 0)
        #expect(script.start(near: 7) == 8)
        #expect(script.start(near: 10) == 8)
        #expect(script.start(near: 4) == 4, "where the creator put it")
    }

    /// Cues aren't spoken: a sentence's place is the same with them and without.
    @Test func cuesDontMoveSentences() {
        let cued = ScriptSentences(text: "One two three. [pause] Four five [smile] six seven. Eight nine.")
        let plain = ScriptSentences(text: "One two three. Four five six seven. Eight nine.")
        #expect(cued.words.tokens == plain.words.tokens)
        for word in 0...cued.count { #expect(cued.sentence(around: word) == plain.sentence(around: word)) }
        #expect(cued.sentence(around: 4) == 3..<7)
    }

    @Test(arguments: [
        ("今日は朝の習慣について話します。まず窓を開けて深呼吸をします。そして水を飲みます。", "まず窓", CueLanguage.japanese),
        ("أهلا بكم في قناتي اليوم. سنتحدث عن ثلاث عادات صباحية بسيطة. لا تنسوا الاشتراك في القناة.", "سنتحدث", .arabic),
        ("早上好。今天我们谈谈三个简单的早晨习惯。别忘了关注我。", "今天", .chineseSimplified),
        ("Guten Morgen zusammen. Heute geht es um drei einfache Gewohnheiten am Morgen. Vergiss nicht zu folgen.", "Heute", .german),
        ("आज सुबह की बात करते हैं। पहले हम खिड़की खोलते हैं और गहरी साँस लेते हैं। फिर पानी पीते हैं।", "पहले", .hindi),
    ])
    func everyLanguageGoesBackToItsSentence(_ text: String, _ second: String, _ language: CueLanguage) throws {
        let script = ScriptSentences(text: text, language: language)
        let start = try #require(ScriptWords.tokens(in: second, language: language).first.flatMap { script.words.tokens.firstIndex(of: $0) })
        #expect(script.sentence(around: start + 1).lowerBound == start)
        #expect(script.next(afterStoppingAt: start + 2, heard: true) == start)
    }

    /// Thai writes no full stops: a paragraph is one sentence, and a long one goes on from the word.
    @Test func thaiGoesOnFromTheWordInALongParagraph() {
        let text = "สวัสดีทุกคนวันนี้เราจะมาพูดถึงนิสัยตอนเช้าที่เรียบง่ายสามอย่างที่ช่วยให้คุณเริ่มต้นวันใหม่ได้อย่างสดชื่นและมีพลังมากขึ้นก่อนอื่นให้เปิดหน้าต่างแล้วหายใจลึกๆจากนั้นดื่มน้ำหนึ่งแก้วแล้วเขียนสิ่งที่อยากทำวันนี้ลงในสมุดสามข้อ"
        let script = ScriptSentences(text: text, language: .thai)
        #expect(script.count > 40)
        #expect(script.next(afterStoppingAt: 10, heard: true) == 0)
        #expect(script.next(afterStoppingAt: 30, heard: true) == 30)
    }

    // MARK: - Places

    @Test func aPlaceIsTheSameWordInAnyLanguagesCut() {
        // Spelled out, "3" is one word in English and the place doesn't move; "150" is several.
        let text = "It took 150 days. Then we won.\nSecond paragraph here."
        let plain = ScriptWords(text: text), english = ScriptWords(text: text, language: .english)
        #expect(english.count > plain.count)
        for word in 0...plain.count {
            let place = plain.place(ofWord: word)
            #expect(english.place(ofWord: english.word(at: place)) == place)
        }
        let inside = english.word(at: plain.place(ofWord: 2))
        #expect(english.tokens[inside] == "one", "a number starts at its first word")
    }

    @Test func aPlaceInsideAWordIsThatWord() {
        let words = ScriptWords(text: "Hello there\nSecond line")
        #expect(words.word(at: ScriptPlace(paragraph: 0, character: 8)) == 1)
        #expect(words.word(at: ScriptPlace(paragraph: 5, character: 0)) == 4, "a paragraph that isn't there is the end")
        #expect(words.place(ofWord: 4) == ScriptPlace(paragraph: 2, character: 0))
        #expect(ScriptWords(text: "").word(at: .top) == 0)
    }
}
