//
//  JoinRepeatTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where a part stops when the next one says again what it said (`JoinRepeat`), in the words of the text it read.
@Suite("JoinRepeat")
struct JoinRepeatTests {
    private let script = ContinuationData.script()

    private func take(_ number: Int, from start: String? = nil, until stop: String?) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop)
    }

    private func word(_ phrase: String) -> Int {
        ScriptWords(text: script.text, language: script.language).word(at: ContinuationData.place(phrase, in: script))
    }

    @Test func aPartStoppedInsideASentenceKeepsUpToThatSentence() {
        let kept = JoinRepeat.kept(by: take(1, until: "caderno azul"), before: take(2, from: "Eu anoto", until: "Segunda parte"), script: script)
        #expect(kept == 0..<word("Eu anoto"))
    }

    /// Two parts that overlap by whole sentences: the first stops where the second starts.
    @Test func anOverlapOfWholeSentencesIsSaidOnce() {
        let kept = JoinRepeat.kept(by: take(1, until: "Segunda parte"), before: take(2, from: "Se a ideia", until: "Terceira parte"), script: script)
        #expect(kept == 0..<word("Se a ideia"))
    }

    @Test func nothingSaidTwiceKeepsThePartWhole() {
        #expect(JoinRepeat.kept(by: take(1, until: "Segunda parte"), before: take(2, from: "Segunda parte", until: nil), script: script) == nil)
        #expect(JoinRepeat.kept(by: take(1, until: "caderno azul"), before: take(2, from: "Terceira parte", until: nil), script: script) == nil,
                "a gap after it: the next part says none of it")
        #expect(JoinRepeat.kept(by: take(1, until: "caderno azul"), before: take(2, until: "Segunda parte"), script: script) == nil,
                "a try of the same passage, from the same word, isn't a part after it")
    }

    /// The text it read is the one cut: a take whose script was edited since keeps its own words.
    @Test func theWordsAreTheOnesItRead() {
        var first = take(1, until: "caderno azul")
        first.scriptReference = script
        var edited = script
        edited.text = "Abertura nova. " + script.text
        let kept = JoinRepeat.kept(by: first, before: take(2, from: "Eu anoto", until: "Segunda parte"), script: edited)
        #expect(kept == 0..<word("Eu anoto"))
    }
}
