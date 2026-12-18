//
//  ScriptLanguagePhrasesTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

@Suite("ScriptLanguagePhrases")
struct ScriptLanguagePhrasesTests {
    @Test func eachSentenceAndEveryRunOfThreeWords() {
        let phrases = ScriptLanguagePhrases.phrases(in: "Sabahlarımı değiştiren üç alışkanlık var. İlk olarak, su içiyorum.")
        #expect(phrases.first == .init(text: "Sabahlarımı değiştiren üç alışkanlık var", count: ScriptLanguagePhrases.sentenceCount))
        #expect(phrases.contains(.init(text: "İlk olarak su içiyorum", count: ScriptLanguagePhrases.sentenceCount)))
        #expect(phrases.contains(.init(text: "değiştiren üç alışkanlık", count: ScriptLanguagePhrases.runCount)))
        #expect(phrases.contains(.init(text: "olarak su içiyorum", count: ScriptLanguagePhrases.runCount)))
        // Runs stay inside a sentence.
        #expect(!phrases.contains { $0.text == "alışkanlık var İlk" })
    }

    @Test func aRepeatedPhraseCountsOnce() {
        let phrases = ScriptLanguagePhrases.phrases(in: "One two three four. One two three five.")
        #expect(phrases.filter { $0.text == "One two three" }.count == 1)
    }

    @Test func aScriptWithoutSpacesLearnsWholeSentences() {
        let phrases = ScriptLanguagePhrases.phrases(in: "ฉันชอบกาแฟ ทุกเช้า")
        #expect(!phrases.isEmpty)
        #expect(phrases.allSatisfy { $0.count == ScriptLanguagePhrases.sentenceCount })
    }

    @Test func anEmptyScriptHasNoPhrases() {
        #expect(ScriptLanguagePhrases.phrases(in: "  \n…  ").isEmpty)
    }

    @Test func aLongScriptStopsAtTheLimit() {
        let script = (0..<400).map { "word\($0) more\($0) words\($0) here\($0)." }.joined(separator: " ")
        #expect(ScriptLanguagePhrases.phrases(in: script).count == ScriptLanguagePhrases.limit)
    }
}
