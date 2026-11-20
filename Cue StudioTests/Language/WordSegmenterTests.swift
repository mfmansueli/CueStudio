//
//  WordSegmenterTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("WordSegmenter")
struct WordSegmenterTests {
    @Test func textWithSpacesIsLeftAlone() {
        #expect(!WordSegmenter.containsUnspacedScript("Olá, você! Here we go."))
        #expect(!WordSegmenter.containsUnspacedScript("안녕하세요 여러분"))
        #expect(!WordSegmenter.containsUnspacedScript("مرحبا بكم"))
        #expect(WordSegmenter.segments(of: "você").map(\.word) == ["você"])
    }

    @Test func japaneseChineseAndThaiAreSplitIntoWords() {
        #expect(WordSegmenter.containsUnspacedScript("水を飲みます"))
        #expect(WordSegmenter.containsUnspacedScript("喝一杯水"))
        #expect(WordSegmenter.containsUnspacedScript("ดื่มน้ำ"))
        #expect(WordSegmenter.segments(of: "水を一杯飲みます").count > 2)
        #expect(WordSegmenter.segments(of: "我在看手机之前先喝一杯水").count > 4)
        #expect(WordSegmenter.segments(of: "ฉันดื่มน้ำหนึ่งแก้ว").count > 2)
    }

    @Test func segmentsKnowWhereTheyStart() {
        let run = "我喝水"
        for segment in WordSegmenter.segments(of: run) {
            let start = run.index(run.startIndex, offsetBy: segment.offset)
            #expect(run[start...].hasPrefix(segment.word))
        }
    }

    /// The app's own words stay whole where the system's dictionary splits them: « 提词器 » came out « 提|词|器 », and its caption lit
    /// « 词 » alone (the Chinese store pictures, 20/11).
    @Test func theAppsChineseWordsStayWhole() {
        #expect(WordSegmenter.segments(of: "对着提词器读", language: .chineseSimplified).map(\.word) == ["对着", "提词器", "读"])
        #expect(WordSegmenter.segments(of: "對著提詞器讀", language: .chineseTraditional).map(\.word).contains("提詞器"))
        // Taiwan says 提詞機 and 唸稿: « 看著提詞機唸稿 » came out « 看|著|提|詞|機|唸|稿 ».
        #expect(WordSegmenter.segments(of: "看著提詞機唸稿", language: .chineseTraditional).map(\.word).suffix(2) == ["提詞機", "唸稿"])
        #expect(WordTokenizer.displayWords(in: "对着提词器读，", language: .chineseSimplified) == ["对着", "提词器", "读，"])
        for segment in WordSegmenter.segments(of: "对着提词器读") {
            #expect(!["提", "词", "器"].contains(segment.word))
        }
    }

    /// Thai's word for the teleprompter stays whole: the dictionary cut « เทเลพรอมพ์เตอร์ » in six, and its caption lit « พร » alone
    /// (the Thai store pictures, 20/11).
    @Test func theAppsThaiWordStaysWhole() {
        let words = WordSegmenter.segments(of: "อ่านบนเทเลพรอมพ์เตอร์และอัด", language: .thai).map(\.word)
        #expect(words.contains("เทเลพรอมพ์เตอร์"))
        #expect(!words.contains("พร"))
        #expect(WordSegmenter.segments(of: "เทเลพรอมพ์เตอร์").map(\.word) == ["เทเลพรอมพ์เตอร์"])
    }

    /// Drawn, the word never breaks at a line's end: the prompter joins its letters (word joiners), the script page refuses a break
    /// inside it (« อ่านบนเทเล / พรอมพ์เตอร์ » on the iPhone's prompter and « เทเลพร / อมพ์เตอร์ » on the script page, 20/11).
    @Test func theAppsWordsNeverBreakAtALinesEnd() {
        let line = "อ่านบนเทเลพรอมพ์เตอร์และอัด"
        let drawn = WordSegmenter.keepingWordsWhole(line)
        #expect(drawn != line)
        #expect(drawn.replacingOccurrences(of: "\u{2060}", with: "") == line)
        #expect(WordSegmenter.keepingWordsWhole("Here are three habits.") == "Here are three habits.")
        #expect(WordSegmenter.keepingWordsWhole("对着提词器读").replacingOccurrences(of: "\u{2060}", with: "") == "对着提词器读")

        let text = line as NSString
        let word = text.range(of: "เทเลพรอมพ์เตอร์")
        #expect(!WordSegmenter.breaksInsideWord(text, at: word.location))
        #expect(!WordSegmenter.breaksInsideWord(text, at: NSMaxRange(word)))
        for offset in (word.location + 1)..<NSMaxRange(word) {
            #expect(WordSegmenter.breaksInsideWord(text, at: offset))
        }
        #expect(!WordSegmenter.breaksInsideWord("อ่านบนเทเล" as NSString, at: 4))
    }

    /// A full-width mark carries its own room: « Cue Studio，␣我能 » showed a gap a Chinese reader saw twice (the store pictures, 20/11).
    @Test func fullWidthPunctuationTakesNoSpace() {
        #expect(CaptionText.joined(["有了", "Cue", "Studio，", "我", "能"]) == "有了 Cue Studio，我能")
        #expect(CaptionText.joined(["很", "开心。", "Cue"]) == "很开心。Cue")
        #expect(CaptionText.joined(["Olá,", "você!", "Here"]) == "Olá, você! Here")
        #expect(CaptionText.joined(["Studio，", "我"], breaks: [0]) == "Studio，\n我")
    }

    @Test func wordCountsWorkInEveryScript() {
        #expect(WordSegmenter.wordCount(in: "Here are three habits.") == 4)
        #expect(WordSegmenter.wordCount(in: "这是改变我早晨的三个习惯。") > 4)
    }
}
