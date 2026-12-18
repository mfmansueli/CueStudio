//
//  ScriptStripTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The state strip (v29 · 4.1) in every state of 04 · F2: the switch or RECORDED, the one yellow line a changed recording has, and
/// whether the tools row offers "✦ Shape".
@Suite("Script strip")
struct ScriptStripTests {
    private func take(_ script: Script, number: Int, version: Int = 1) -> Take {
        var take = TestData.take(scriptID: script.id, number: number)
        take.scriptVersion = version
        return take
    }

    /// The owner took the line of details off the strip (31/10/2026): a ready script has its switch and nothing in words.
    @Test func aReadyScriptHasItsSwitchNoLineAndOffersShapeWhenThereAreNoCues() {
        let script = TestData.script(text: "Words with no cues at all.", type: .list)
        let strip = ScriptStrip(script: script, takes: [], isEdited: false)
        #expect(strip.state == .ready)
        #expect(strip.signal == nil)
        #expect(strip.canShape && strip.showsReadySwitch && strip.isReady && !strip.recordsAgain)
    }

    @Test func shapeIsNotOfferedWithCuesButADisclosureIsNotOne() {
        let withCues = TestData.script(text: "Hook. [pause] Body. [smile]")
        #expect(!ScriptStrip(script: withCues, takes: [], isEdited: false).canShape)
        #expect(ScriptStrip(script: withCues, takes: [], isEdited: false).cueCount == 2)
        #expect(!ScriptStrip(script: TestData.script(text: ""), takes: [], isEdited: false).canShape)
        let disclosed = TestData.script(text: ScriptTextEditing.addingDisclosure(to: "No cues here.", language: .english))
        #expect(ScriptStrip(script: disclosed, takes: [], isEdited: false).canShape)
    }

    /// The switch, off, says it is a draft: no "Draft" beside it, edited or not.
    @Test func aDraftIsItsSwitchOffEditedOrNot() {
        let draft = TestData.script(text: "Some words", isFinished: false)
        for edited in [false, true] {
            let strip = ScriptStrip(script: draft, takes: [], isEdited: edited)
            #expect(strip.state == .draft)
            #expect(strip.signal == nil)
            #expect(strip.showsReadySwitch && !strip.isReady)
        }
    }

    @Test func aRecordedScriptOffersRetakeAndNoDone() {
        let script = TestData.script(text: "Words", isFinished: false)
        let strip = ScriptStrip(script: script, takes: [take(script, number: 1)], isEdited: false)
        #expect(strip.state == .recorded)
        #expect(!strip.showsReadySwitch && strip.recordsAgain)
        #expect(strip.signal == nil, "unchanged since its take: RECORDED says it all")
    }

    /// Recorded in parts, the button goes on; without a take there is nothing to go on from.
    @Test func aScriptWithPartsLeftContinues() {
        let script = ContinuationData.script()
        let first = ContinuationData.take(1, of: script, until: "Segunda parte")
        var left = TakesLeftToRecord()
        let asked = left.answer(for: script, takes: [first])
        #expect(asked)
        #expect(ScriptStrip(script: script, takes: [first], isEdited: false, hasPartsLeft: true).hasPartsLeft)
        #expect(!ScriptStrip(script: script, takes: [], isEdited: false, hasPartsLeft: true).hasPartsLeft)
        // The same question again, another network's takes, and the script read to its end.
        let again = left.answer(for: script, takes: [first])
        #expect(again)
        var elsewhere = script
        elsewhere.platform = .tiktok
        let otherNetwork = left.answer(for: elsewhere, takes: [first])
        #expect(!otherNetwork)
        let rest = ContinuationData.take(2, of: script, from: "Segunda parte", until: nil)
        let readToTheEnd = left.answer(for: script, takes: [rest, first])
        #expect(!readToTheEnd)
        let old = left.answer(for: script, takes: [ContinuationData.oldTake(1, of: script, share: 0.3)])
        #expect(!old)
    }

    @Test func aRecordedScriptThatChangedSaysSoInYellow() {
        var script = TestData.script(text: "Words")
        script.version = 2
        let strip = ScriptStrip(script: script, takes: [take(script, number: 1), take(script, number: 3)], isEdited: true)
        #expect(strip.isChangedSinceLastTake)
        #expect(strip.signal == "Changed since the last take")
    }
}
