//
//  ScriptVocabularyTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("Script vocabulary")
struct ScriptVocabularyTests {
    @Test func namesAndLongWordsComeFirstAndEachWordOnce() {
        let terms = ScriptVocabulary.terms(in: "Today I met Marcela and we talked about photosynthesis. Marcela knows plants well.")
        #expect(terms.first == "Marcela")
        #expect(terms.contains("photosynthesis"))
        #expect(terms.filter { $0.lowercased() == "marcela" }.count == 1)
        #expect(!terms.contains("and"))
    }

    @Test func cuesAndNumbersAreLeftOut() {
        let terms = ScriptVocabulary.terms(in: "[pause] Chapter 2020 starts with orchestras.")
        #expect(!terms.contains("pause"))
        #expect(!terms.contains("2020"))
        #expect(terms.contains("orchestras"))
    }

    @Test func theListIsCapped() {
        // 300 distinct words of letters only: words with digits are never handed over.
        let letters = Array("abcdefghijklmnopqrstuvwxyz")
        let words: [String] = (0..<300).map { (index: Int) -> String in "word\(letters[index / 26])\(letters[index % 26])" }
        let script = words.joined(separator: " ")
        #expect(ScriptVocabulary.terms(in: script).count == ScriptVocabulary.limit)
        #expect(ScriptVocabulary.terms(in: "word1 word2 word3").isEmpty)
    }

    @Test func aScriptWithNoWordsHasNoTerms() {
        #expect(ScriptVocabulary.terms(in: "").isEmpty)
    }
}
