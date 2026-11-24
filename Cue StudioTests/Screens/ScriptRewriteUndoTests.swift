//
//  ScriptRewriteUndoTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A tool's rewrite of the whole script is a step of the page's undo history (`ScriptDetailViewModel+RewriteUndo`): ⌘Z and the cues bar's ↶
/// take it back with its version, ⌘⇧Z puts it back, the toast's Undo goes the same way, and nothing of it is left once the creator edits or
/// leaves the page.
@MainActor
@Suite("Script page · rewrite undo")
struct ScriptRewriteUndoTests {
    private struct Scenario {
        let viewModel: ScriptDetailViewModel
        let library: ScriptLibraryService
        let toast: ToastService
        let manager: UndoManager
        let defaults: TestDefaults
    }

    private func makeScenario(script: Script, takeCount: Int = 0) -> Scenario {
        let defaults = TestDefaults()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]), now: { TestData.now })
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: (0..<takeCount).map {
            TestData.take(scriptID: script.id, number: $0 + 1)
        }))
        takes.load()
        let toast = ToastService()
        let viewModel = ScriptDetailViewModel(
            scriptID: script.id, library: library, takes: takes, preferences: PreferencesService(defaults: defaults.defaults),
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(), writer: FakeScriptWriter(), toast: toast
        )
        let manager = UndoManager()
        viewModel.undoManager = manager
        return Scenario(viewModel: viewModel, library: library, toast: toast, manager: manager, defaults: defaults)
    }

    @Test func commandZTakesTheRewriteBackWithItsVersionAndRedoPutsItBack() async {
        let script = TestData.script(text: "Calm words.", version: 1)
        let scenario = makeScenario(script: script, takeCount: 2)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.library.script(id: script.id)?.text == "Rewritten with energy!")
        #expect(scenario.library.script(id: script.id)?.version == 2)
        #expect(scenario.manager.canUndo)
        scenario.manager.undo()
        #expect(scenario.library.script(id: script.id)?.text == "Calm words.")
        #expect(scenario.library.script(id: script.id)?.version == 1)
        #expect(scenario.viewModel.page.text == "Calm words.")
        #expect(scenario.manager.canRedo)
        scenario.manager.redo()
        #expect(scenario.library.script(id: script.id)?.text == "Rewritten with energy!")
        #expect(scenario.library.script(id: script.id)?.version == 2)
        #expect(scenario.viewModel.page.text == "Rewritten with energy!")
        #expect(scenario.manager.canUndo)
    }

    /// The toast's Undo is the history's step: afterwards ⌘⇧Z can put the rewrite back.
    @Test func theToastsUndoGoesThroughTheHistory() async {
        let script = TestData.script(text: "Buy this.", type: .ad)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.addDisclosure)
        scenario.toast.action?.perform()
        #expect(scenario.library.script(id: script.id)?.text == "Buy this.")
        #expect(scenario.manager.canRedo && !scenario.manager.canUndo)
        scenario.manager.redo()
        #expect(scenario.library.script(id: script.id)?.text.hasPrefix("[paid partnership] ") == true)
    }

    /// An edit after the rewrite ends it: ⌘Z belongs to the creator's letters (the text view's own history) from then on, and the toast's Undo
    /// still puts the old words back as before.
    @Test func anEditAfterTheRewriteTakesItOutOfTheHistory() async {
        let script = TestData.script(text: "Calm words.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.moreEnergy)
        scenario.viewModel.page.text += " More."
        scenario.viewModel.pageDidEdit()
        // The history's open group closes with the run loop's turn.
        await Wait.until { !scenario.manager.canUndo }
        #expect(!scenario.manager.canUndo)
        scenario.toast.action?.perform()
        #expect(scenario.library.script(id: script.id)?.text == "Calm words.")
        #expect(!scenario.manager.canRedo)
    }

    /// Off the page nothing goes into the history, and leaving takes out what was there: ⌘Z elsewhere never changes this script.
    @Test func offThePageNothingStaysInTheHistory() async {
        let script = TestData.script(text: "Calm words.", type: .ad)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.manager.canUndo)
        scenario.viewModel.isOnScreen = false
        scenario.viewModel.forgetRewrite()
        await Wait.until { !scenario.manager.canUndo }
        #expect(!scenario.manager.canUndo)
        await scenario.viewModel.run(.addDisclosure)
        #expect(scenario.library.script(id: script.id)?.text.hasPrefix("[paid partnership] ") == true)
        #expect(!scenario.manager.canUndo)
    }

    /// The cues bar's ↶ takes back what was typed first, then the page's step; its ↷ puts the page's step back when the text view has nothing
    /// to redo.
    @Test func theCuesBarReachesThePagesHistoryAfterTheEditorsOwn() async {
        final class Words {
            var text = ""
        }
        let words = Words()
        let typing = UndoManager()
        typing.groupsByEvent = false
        let page = UndoManager()
        page.groupsByEvent = false
        let undo = ScriptEditorUndo()
        undo.attach(typing)
        undo.followPage(page)
        page.beginUndoGrouping()
        page.registerUndo(withTarget: words) { [weak page] words in
            words.text = "before"
            page?.registerUndo(withTarget: words) { $0.text = "rewritten" }
        }
        page.endUndoGrouping()
        words.text = "rewritten"
        typing.beginUndoGrouping()
        typing.registerUndo(withTarget: words) { $0.text = "rewritten" }
        typing.endUndoGrouping()
        words.text = "rewritten typed"
        await Wait.until { undo.canUndo }
        undo.undo()
        #expect(words.text == "rewritten")
        #expect(!undo.takePageStep(), "the typing is the text view's own step")
        #expect(undo.canUndo)
        undo.undo()
        #expect(words.text == "before")
        // The page's step: the editor takes its words whole, once.
        #expect(undo.takePageStep())
        #expect(!undo.takePageStep())
        #expect(!undo.canUndo && undo.canRedo)
    }
}
