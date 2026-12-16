//
//  TakeContinuationTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where the next take starts, for the takes a script has (`TakeContinuation`): the owner's scenarios of 16/12/2026, without a recorder.
@Suite("TakeContinuation")
struct TakeContinuationTests {
    private let script = ContinuationData.script()

    /// The words the next take starts with, given the takes oldest first; "the top" when nothing is left to go on from.
    private func next(_ takes: [Take], in script: Script? = nil) -> String {
        let script = script ?? self.script
        return ContinuationData.words(at: TakeContinuation(takes: takes.reversed(), script: script).next?.place, in: script)
    }

    private func take(_ number: Int, from start: String? = nil, until stop: String?, heard: Bool = true, startsOver: Bool = false) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop, heard: heard, startsOver: startsOver)
    }

    /// The four parts of the script, one take each.
    private var parts: [Take] {
        [
            take(1, until: "Segunda parte", startsOver: true), take(2, from: "Segunda parte", until: "Terceira parte"),
            take(3, from: "Terceira parte", until: "Última parte"), take(4, from: "Última parte", until: nil),
        ]
    }

    // MARK: - On and on

    @Test func aScriptRecordedInFourTakesGoesOnPartByPart() {
        #expect(next([]) == "the top")
        #expect(next(Array(parts.prefix(1))) == "segunda parte o")
        #expect(next(Array(parts.prefix(2))) == "terceira parte a")
        #expect(next(Array(parts.prefix(3))) == "ultima parte a")
        #expect(next(parts) == "the top", "read to its end")
    }

    @Test func itSaysWhichTakeItComesAfter() {
        #expect(TakeContinuation(takes: parts.prefix(3).reversed(), script: script).next?.takeNumber == 3)
        #expect(TakeContinuation(takes: parts.prefix(3).reversed(), script: script).isInParts)
    }

    @Test func aTakeStoppedInsideASentenceGoesBackToItsStart() {
        #expect(next([take(1, until: "caderno azul", startsOver: true)]) == "eu anoto a")
        #expect(next([take(1, until: "caderno azul", heard: false, startsOver: true)]) == "eu anoto a")
    }

    @Test func aFalseStartLeavesThePlaceWhereItWas() {
        #expect(next([parts[0], take(2, from: "Segunda parte", until: "parte: o cenário")]) == "segunda parte o")
        // The text never moved.
        #expect(next([parts[0], take(2, from: "Segunda parte", until: "Segunda parte")]) == "segunda parte o")
    }

    /// "…antes de continuar" closes three parts: each stop is its own place.
    @Test func repeatedSentencesKeepTheirPlaces() {
        let second = take(2, from: "Segunda parte", until: "Terceira parte", startsOver: false)
        #expect(second.reading?.end != parts[0].reading?.end)
        #expect(next([parts[0], second]) == "terceira parte a")
    }

    // MARK: - Retakes, deletes, starting over

    @Test func aRetakeOfAnEarlierPartGoesOnAfterTheLast() {
        #expect(next(Array(parts.prefix(3)) + [take(4, until: "Segunda parte")]) == "ultima parte a")
        #expect(TakeContinuation.start(of: parts[0], in: script) == nil, "the top")
        #expect(ContinuationData.words(at: TakeContinuation.start(of: parts[1], in: script), in: script) == "segunda parte o")
    }

    @Test func deletingTheLastPartGoesBackToItsStartAndUndoForward() {
        #expect(next(Array(parts.prefix(2))) == "terceira parte a")
        #expect(next(Array(parts.prefix(1))) == "segunda parte o")
    }

    @Test func aMissingPartIsOfferedOnceTheEndIsReached() {
        #expect(next([parts[0], parts[2]]) == "ultima parte a")
        let gone = TakeContinuation(takes: [parts[3], parts[2], parts[0]], script: script).next
        #expect(ContinuationData.words(at: gone?.place, in: script) == "segunda parte o")
        #expect(gone?.takeNumber == 1)
    }

    @Test func startingOverLeavesTheOldTakesOut() {
        let again = take(5, until: "Eu gravo perto", startsOver: true)
        #expect(next(Array(parts.prefix(3)) + [again]) == "eu gravo perto")
    }

    // MARK: - Whole takes

    @Test func wholeTakesAlwaysStartAtTheTop() {
        let whole = take(1, until: nil, startsOver: true)
        #expect(next([whole]) == "the top")
        #expect(!TakeContinuation(takes: [whole], script: script).isInParts)
        #expect(next([whole, take(2, until: nil)]) == "the top")
        // Another whole run abandoned half way, through Retake or from the top.
        #expect(next([whole, take(2, until: "Terceira parte")]) == "the top")
        #expect(next([whole, take(2, until: "Terceira parte", startsOver: true)]) == "the top")
        // A few words short of the end.
        #expect(next([take(1, until: "sua primeira ideia", startsOver: true)]) == "the top")
        #expect(next([take(1, until: "Agora me conta", heard: false, startsOver: true)]) == "the top")
    }

    /// The editor's recorder over a whole take, for a three-second pickup: the take already has what follows it.
    @Test func aPickupOverAWholeTakeLeadsToTheTop() {
        let whole = take(1, until: nil, startsOver: true)
        #expect(next([whole, take(2, from: "Terceira parte", until: "Eu não tento")]) == "the top")
    }

    @Test func takesFromBeforeCountOnlyWhenWhole() {
        let whole = ContinuationData.oldTake(1, of: script, share: 0.8), part = ContinuationData.oldTake(1, of: script, share: 0.3)
        #expect(next([whole]) == "the top" && next([part]) == "the top")
        #expect(next([whole, take(2, until: "Segunda parte", startsOver: true)]) == "the top")
        #expect(next([part, take(2, until: "Segunda parte", startsOver: true)]) == "segunda parte o")
        // Trimmed in Quick edit, it is still the recording it was.
        var trimmed = whole
        trimmed.edit = TakeEdit(sourceDuration: whole.duration, aspect: .portrait)
        trimmed.duration = 5
        #expect(next([trimmed, take(2, until: "Segunda parte", startsOver: true)]) == "the top")
    }

    // MARK: - An edited script

    private func edited(_ old: String, _ new: String) -> Script {
        var script = script
        script.text = script.text.replacingOccurrences(of: old, with: new)
        script.version += 1
        return script
    }

    @Test func anEditedScriptKeepsThePlace() {
        let taken = Array(parts.prefix(1))
        #expect(next(taken, in: edited("Primeira parte: a ideia.", "Oi, gente! Primeira parte: a ideia.")) == "segunda parte o")
        #expect(next(taken, in: edited("sempre antes do café da manhã", "todo dia cedo")) == "segunda parte o")
        #expect(next(taken, in: edited("Segunda parte:", "Antes, um aviso. Segunda parte:")) == "antes um aviso")
        #expect(next(taken, in: edited("Segunda parte: o cenário. Eu gravo", "Vamos ao cenário. Eu gravo")) == "vamos ao cenario")
    }

    @Test func aRewrittenScriptStartsAtTheTop() {
        var rewritten = script
        rewritten.text = "Um texto novo, sobre outra coisa.\n\nNada do que foi lido continua aqui, nem uma frase sequer do roteiro de antes."
        rewritten.version += 1
        #expect(next(Array(parts.prefix(3)), in: rewritten) == "the top")
        #expect(TakeContinuation.start(of: parts[1], in: rewritten) == nil)
    }

    @Test func anEmptyScriptHasNoPlace() {
        var empty = script
        empty.text = "[pause]"
        #expect(next(parts, in: empty) == "the top")
    }

    // MARK: - Short scripts and other writing

    @Test func aShortScriptHasItsPartsToo() {
        let short = TestData.script()
        let first = ContinuationData.take(1, of: short, until: "Body line", startsOver: true)
        #expect(next([first], in: short) == "body line call")
        #expect(next([first, ContinuationData.take(2, of: short, from: "Body line", until: nil)], in: short) == "the top")
    }

    @Test func japaneseGoesOnAtItsSentence() {
        let text = "今日は朝の習慣について話します。まず窓を開けて深呼吸をします。そして水を飲みます。\n\n次に、今日やりたいことを三つ書きます。最後に、好きな音楽を聴きます。"
        let script = TestData.script(text: text, language: .japanese)
        let words = ScriptWords(text: text, language: .japanese)
        let window = ContinuationData.place("まず窓", in: script)
        var take = ContinuationData.take(1, of: script, until: nil, startsOver: true)
        take.reading?.end = words.place(ofWord: words.word(at: window) + 3)
        #expect(TakeContinuation(takes: [take], script: script).next?.place == window)
    }

    /// The rule runs on opening, on coming back and when the takes change: quick on a long script with many takes.
    @Test func manyTakesOfALongScriptAreQuick() {
        let long = TestData.script(text: (1...80).map { "Sentence number \($0) says one thing and nothing more than that." }.joined(separator: " "))
        var older = long
        older.text += " One last line."
        let takes = (1...40).map { ContinuationData.take($0, of: $0.isMultiple(of: 2) ? long : older, until: "Sentence number 40") }
        let clock = ContinuousClock()
        let spent = clock.measure { _ = TakeContinuation(takes: takes.reversed(), script: long) }
        #expect(spent < .seconds(2), "in Debug, on a busy Mac")
    }
}
