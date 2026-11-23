//
//  ScriptPageAIWordsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The AI's words on a script's page against what else changes the page: a cue tapped while a selection is rewritten or while its words
/// wait for ✓, and the claims of words the AI wrote that leave the page (back, Record, a new version in the voice) being checked again.
@MainActor
@Suite("Script page · the AI's words")
struct ScriptPageAIWordsTests {
    private struct Scenario {
        let viewModel: ScriptDetailViewModel
        let library: ScriptLibraryService
        let writer: FakeScriptWriter
        let profile: CreatorProfileService
        let defaults: TestDefaults
    }

    private func makeScenario(script: Script) -> Scenario {
        let defaults = TestDefaults()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]), now: { TestData.now })
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: []))
        takes.load()
        let writer = FakeScriptWriter()
        let profile = CreatorProfileService(defaults: defaults.defaults)
        let viewModel = ScriptDetailViewModel(
            scriptID: script.id, startsEditing: false, writing: nil, revealPause: .zero,
            library: library, takes: takes, preferences: PreferencesService(defaults: defaults.defaults), profile: profile,
            rules: TestData.rulesService(), writer: writer, toast: ToastService()
        )
        return Scenario(viewModel: viewModel, library: library, writer: writer, profile: profile, defaults: defaults)
    }

    private func voice(_ scenario: Scenario) {
        scenario.profile.saveVoiceSetup(niches: [.tech], vocabulary: .simple, sounds: [.casual])
    }

    /// A cue tapped on the bar while a selection is being rewritten waits like typing does: the rewrite lands (QA hunt 23/11/2026: the cue
    /// changed the words and the answer was dropped with nothing said).
    @Test func aCueTappedWhileASelectionIsRewrittenDoesntDropTheRewrite() async {
        let text = "Hello there my friend. More words follow."
        let scenario = makeScenario(script: TestData.script(text: text))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        viewModel.page.selection = 0..<21
        scenario.writer.whileRewriting = { viewModel.insertCue(named: "Pause") }
        await viewModel.rewriteSelection(.shorter)
        #expect(viewModel.page.passage?.original == "Hello there my friend")
        #expect(viewModel.page.text == "Rewritten with energy!. More words follow.")
    }

    /// A cue put in while the AI's words wait for ✓/↺/✦ keeps them, as typing does: Try again can't later rewrite words the cue moved.
    @Test func aCueKeepsTheRewrittenWordsLikeTyping() async {
        let scenario = makeScenario(script: TestData.script(text: "Intro words here. Hello there my friend. More words follow."))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        viewModel.page.selection = 18..<39
        await viewModel.rewriteSelection(.rewrite)
        #expect(viewModel.page.passage != nil)
        viewModel.page.selection = nil
        viewModel.page.caret = 0
        viewModel.insertCue(named: "Pause")
        #expect(viewModel.page.passage == nil, "the violet words stayed over words the cue moved")
        #expect(viewModel.page.text.contains("Rewritten with energy!"))
    }

    /// Leaving with the AI's words still waiting for ✓ keeps them, and a script whose claims were checked is to be checked again, as ✓ Keep says.
    @Test func leavingWithRewrittenWordsBringsTheFactCheckBack() async {
        var script = TestData.script(text: "Hello there my friend. More words follow.")
        script.factCheck = true
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.library.markFactChecked(script.id)
        let viewModel = scenario.viewModel
        viewModel.page.selection = 0..<21
        await viewModel.rewriteSelection(.rewrite)
        viewModel.leavePage()
        #expect(scenario.library.script(id: script.id)?.text == "Rewritten with energy!. More words follow.")
        #expect(scenario.library.script(id: script.id)?.factCheck == true, "the rewritten claims went to the teleprompter unchecked")
    }

    /// A new version in the creator's voice is the AI's words: a script whose claims were checked is to be checked again (decision 9).
    @Test func aNewVersionInTheVoiceBringsTheFactCheckBack() async {
        var script = TestData.script(text: "Coffee has 95 mg of caffeine. Drink it before noon.")
        script.factCheck = true
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        voice(scenario)
        scenario.library.markFactChecked(script.id)
        await scenario.viewModel.rewriteVoice(adjustments: [.notMyPhrase], keepsInProfile: false)
        #expect(scenario.library.script(id: script.id)?.text == "Rewritten with energy!")
        #expect(scenario.library.script(id: script.id)?.factCheck == true, "the rewritten claims went to the teleprompter unchecked")
    }
}
