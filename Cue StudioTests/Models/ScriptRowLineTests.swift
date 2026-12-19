//
//  ScriptRowLineTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("ScriptRowLine")
struct ScriptRowLineTests {
    private func take(_ script: Script, best: Bool = false) -> Take {
        TestData.take(scriptID: script.id, isBest: best)
    }

    /// The owner took the length, the cues and the topic off the list (30/10/2026): a ready script says only its platform.
    @Test func aReadyScriptSaysOnlyItsPlatform() {
        let script = TestData.script(text: "Hook. [pause] Body. [smile] More. [pause]", platform: .tiktok)
        #expect(ScriptRowLine(script: script, state: .ready, takes: [], hasDraft: { _ in false }).values == ["TikTok"])
    }

    @Test func aDraftShowsWhenItWasLastEditedAndABlankOneSaysSo() {
        let draft = TestData.script(text: "Some words", platform: .shorts, isFinished: false)
        let line = ScriptRowLine(script: draft, state: .draft, takes: [], hasDraft: { _ in false })
        #expect(line.values.count == 2 && line.values[0] == "Shorts")
        let blank = TestData.script(title: "", text: "", platform: .reels)
        #expect(ScriptRowLine(script: blank, state: .draft, takes: [], hasDraft: { _ in false }).values == ["Reels", "Blank"])
    }

    /// A draft's age never starts with a sign: French, Swedish and Norwegian write the short form "-5 h", which reads as a
    /// minus, so they get "il y a 5 h"; every other language keeps the short form.
    @Test(arguments: CueLanguage.allCases)
    func aDraftsAgeNeverStartsWithASign(language: CueLanguage) {
        let locale = Locale(identifier: language.interfaceLocalization)
        let ages: [TimeInterval] = [-5 * 3600, -2 * 86400, -10 * 86400]
        for seconds in ages {
            let age = ScriptRowLine.ago(Date(timeIntervalSinceNow: seconds), locale: locale)
            #expect(!age.isEmpty && !"-+\u{2212}".contains(age.first!), "\(language.interfaceLocalization): \(age)")
        }
        #expect(ScriptRowLine.ago(Date(timeIntervalSinceNow: -5 * 3600), locale: Locale(identifier: "en")) == "5h ago")
    }

    @Test func aRecordedScriptShowsItsTakesAndTheStageOfItsVideo() {
        let script = TestData.script(platform: .tiktok)
        let one = ScriptRowLine(script: script, state: .recorded, takes: [take(script)], hasDraft: { _ in false })
        #expect(one.values == ["TikTok", "1 take", "Ready"])
        let two = ScriptRowLine(script: script, state: .recorded, takes: [take(script), take(script)], hasDraft: { _ in false })
        #expect(two.values == ["TikTok", "2 takes", "To pick"])
        let edit = ScriptRowLine(script: script, state: .recorded, takes: [take(script, best: true)], hasDraft: { _ in true })
        #expect(edit.values.last == "In edit")
    }

    /// Only saved says Saved, as Takes does, and nothing asks how a video went out while it is still to finish.
    @Test func aFinishedVideoSaysWhetherItWasSavedOrShared() {
        let script = TestData.script(platform: .tiktok)
        var exported = take(script)
        exported.isExported = true
        func line(_ take: Take, _ deliveries: [DeliveryEvidence]) -> ScriptRowLine {
            let operation = ExportOperation(
                id: UUID(), takeID: take.id, fingerprint: "f", fileName: "f.mov", createdAt: TestData.now, countedAt: TestData.now, deliveries: deliveries
            )
            let facts = TakeFinishFacts(operations: [operation], records: [])
            return ScriptRowLine(script: script, state: .recorded, takes: [take], hasDraft: { _ in false }, finish: { TakeFinish(takes: $0, facts: facts) })
        }
        #expect(line(exported, [.photoLibrary(assetID: nil)]).values.last == "Saved")
        #expect(line(exported, [.tikTokShareKit]).values.last == "Shared")
        #expect(line(take(script), []).values.last == "Ready")
    }

    /// A video recorded in parts says what Takes says of it: its parts and In edit, never "takes" to pick from.
    @Test func aScriptRecordedInPartsShowsItsParts() {
        let script = ContinuationData.script()
        let parts = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
        let line = ScriptRowLine(script: script, state: .recorded, takes: parts, hasDraft: { _ in false })
        #expect(line.values.dropFirst() == ["2 parts", "In edit"])
        let whole = [ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: nil)]
        #expect(ScriptRowLine(script: script, state: .recorded, takes: whole, hasDraft: { _ in false }).values.dropFirst() == ["2 takes", "To pick"])
    }

    @Test func cuesAreCountedWithoutEmptyBrackets() {
        #expect(CueParser.count(in: "A [pause] b [] c [ ] d [look at camera]") == 2)
        #expect(CueParser.count(in: "No cues here.") == 0)
    }
}
