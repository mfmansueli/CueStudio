//
//  ScriptDetailViewModelTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("ScriptDetailViewModel")
struct ScriptDetailViewModelTests {
    private struct Scenario {
        let viewModel: ScriptDetailViewModel
        let library: ScriptLibraryService
        let repository: FakeScriptRepository
        let writer: FakeScriptWriter
        let toast: ToastService
        let defaults: TestDefaults
    }

    private func makeScenario(script: Script, takeCount: Int = 0) -> Scenario {
        let defaults = TestDefaults()
        let repository = FakeScriptRepository(scripts: [script])
        let library = ScriptLibraryService(repository: repository, now: { TestData.now })
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: (0..<takeCount).map {
            TestData.take(scriptID: script.id, number: $0 + 1)
        }))
        takes.load()
        let writer = FakeScriptWriter()
        let toast = ToastService()
        // A creator who has answered the voice: what "In my voice" sends is what they answered.
        let profile = CreatorProfileService(defaults: defaults.defaults)
        profile.saveVoiceSetup(niches: [.tech], vocabulary: .simple, sounds: [.casual, .confident])
        let viewModel = ScriptDetailViewModel(
            scriptID: script.id,
            library: library,
            takes: takes,
            preferences: PreferencesService(defaults: defaults.defaults),
            profile: profile,
            rules: TestData.rulesService(),
            writer: writer,
            toast: toast
        )
        return Scenario(viewModel: viewModel, library: library, repository: repository, writer: writer, toast: toast, defaults: defaults)
    }

    @Test func replacingTheHookSavesRightAway() {
        let script = TestData.script(text: "Old hook.\n\nBody.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.replaceHook(with: "New hook.")
        #expect(scenario.library.script(id: script.id)?.text == "New hook.\n\nBody.")
        #expect(scenario.viewModel.sheet == nil)
    }

    @Test func disclosureIsSavedAndCanBeUndone() async {
        let script = TestData.script(text: "Buy this.", type: .ad)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.addDisclosure)
        #expect(scenario.library.script(id: script.id)?.text.hasPrefix("[paid partnership] ") == true)
        #expect(scenario.viewModel.page.text.hasPrefix("[paid partnership] "))
        scenario.toast.action?.perform()
        #expect(scenario.library.script(id: script.id)?.text == "Buy this.")
        #expect(scenario.viewModel.page.text == "Buy this.")
    }

    @Test func rewriteWithoutTheModelExplainsWhy() async {
        let script = TestData.script(text: "Calm words.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.isAvailable = false
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.library.script(id: script.id)?.text == "Calm words.")
        #expect(scenario.toast.message == "Requires Apple Intelligence.")
    }

    /// A tool rewriting the whole script: the page waits for it (it says so, with Stop), and a Stop drops what the model answers after.
    @Test func aToolsRewriteLocksThePageAndItsStopKeepsTheWords() async {
        let script = TestData.script(text: "Calm words.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.loadPage(startsInDraft: false)
        let viewModel = scenario.viewModel
        let toast = scenario.toast
        scenario.writer.whileRewriting = {
            #expect(viewModel.isTouchingUp)
            #expect(toast.message == "Rewriting the script…")
            #expect(toast.action?.title == "Stop")
            viewModel.stopTouchingUp()
        }
        await viewModel.run(.moreEnergy)
        #expect(scenario.library.script(id: script.id)?.text == "Calm words.")
        #expect(viewModel.page.text == "Calm words.")
        #expect(!viewModel.isTouchingUp)
        #expect(toast.message == nil, "Nothing to say: the creator stopped it")
        // Not stopped: it lands, and the page is free again.
        scenario.writer.whileRewriting = nil
        await viewModel.run(.moreEnergy)
        #expect(scenario.library.script(id: script.id)?.text == "Rewritten with energy!")
    }

    /// A translation makes a copy: the page stays free while it is written.
    @Test func aTranslationLeavesThePageFree() async {
        let scenario = makeScenario(script: TestData.script(text: "Calm words."))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        scenario.writer.whileRewriting = { #expect(!viewModel.isTouchingUp) }
        await viewModel.run(.translate, language: .spanish)
    }

    @Test func inMyVoiceComesFirstAndRewritesWithTheVoice() async {
        let script = TestData.script(text: "Plain words.", type: .apology)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.tools.first == .inMyVoice)
        #expect(scenario.viewModel.tools.contains(.lessDefensive))
        await scenario.viewModel.run(.inMyVoice)
        #expect(scenario.writer.lastRewrite?.tool == .inMyVoice)
        #expect(scenario.writer.lastRewrite?.context.voice?.sounds == [.casual, .confident])
    }

    @Test func newHooksAreWrittenForThisScript() async {
        let script = TestData.script(text: "Old hook.\n\nBody.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.openHooks()
        #expect(scenario.viewModel.sheet == .hooks)
        #expect(scenario.viewModel.hookOptions == ["New hook one.", "New hook two.", "New hook three."])
        await scenario.viewModel.showMoreHooks()
        #expect(scenario.writer.hooksRequested == 2)
    }

    @Test func withoutTheModelHooksComeFromTheFormat() async {
        var script = TestData.script(text: "Old hook.\n\nBody.")
        script.language = .english
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.isAvailable = false
        await scenario.viewModel.openHooks()
        let first = scenario.viewModel.hookOptions
        #expect(first == ScriptTextEditing.hookOptions(from: ScriptStructure.generic(hooksIn: .english).hooks, rotation: 0))
        await scenario.viewModel.showMoreHooks()
        #expect(scenario.viewModel.hookOptions != first)
    }

    /// The format's hooks are read to camera, so they are in the script's language, not the app's.
    @Test func theFormatsHooksAreInTheScriptsLanguage() async {
        var script = TestData.script(text: "Gancho antigo.\n\nCorpo do roteiro.")
        script.language = .portugueseBrazil
        script.type = .review
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.isAvailable = false
        await scenario.viewModel.openHooks()
        let portuguese = ScriptType.review.structure(hooksIn: .portugueseBrazil).hooks
        #expect(!scenario.viewModel.hookOptions.isEmpty)
        #expect(scenario.viewModel.hookOptions.allSatisfy { portuguese.contains($0) })
        #expect(!scenario.viewModel.hookOptions.contains("Honest verdict, no sponsor."))
    }

    @Test func checkedClearsTheFactCheckWithoutReordering() {
        var script = TestData.script()
        script.factCheck = true
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.needsFactCheck)
        scenario.viewModel.markFactChecked()
        #expect(!scenario.viewModel.needsFactCheck)
        #expect(scenario.library.script(id: script.id)?.updatedAt == TestData.now)
        #expect(scenario.toast.message == "Claims reviewed for this version")
        #expect(scenario.library.script(id: script.id)?.factReview?.covers(script.text) == true, "The review of this version is recorded")
    }

    @Test func translationIsSavedAsACopy() async {
        let script = TestData.script(title: "Habits")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.rewrittenText = "Hola."
        scenario.writer.rewrittenBySource = ["Habits": "Hábitos"]
        await scenario.viewModel.run(.translate, language: .spanish)
        let copy = scenario.library.scripts.first { $0.id != script.id }
        #expect(copy?.title == "Hábitos", "the title in the copy's language, never \"Habits (Spanish)\"")
        #expect(copy?.text == "Hola.")
        #expect(scenario.writer.lastRewrite?.context.language == .spanish)
    }

    /// The title the writer couldn't translate stays the source's, with nothing glued to it.
    @Test func aTitleTheWriterLeavesKeepsTheSourcesWords() async {
        let script = TestData.script(title: "Habits", text: "Calm words.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.rewrittenText = "Hola."
        scenario.writer.rewrittenBySource = ["Habits": "Habits"]
        await scenario.viewModel.run(.translate, language: .spanish)
        let copy = scenario.library.scripts.first { $0.id != script.id }
        #expect(copy?.title == "Habits")
    }

    /// There is no default language to translate into: without the creator's pick nothing is sent.
    @Test func translatingWithoutATargetDoesNothing() async {
        let scenario = makeScenario(script: TestData.script(title: "Habits"))
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.translate)
        #expect(scenario.writer.lastRewrite == nil)
        #expect(scenario.library.scripts.count == 1)
    }

    @Test func theRewriteKnowsTheLanguageTheScriptIsWrittenIn() async {
        let portuguese = TestData.script(text: "Esses são três hábitos que mudaram as minhas manhãs. Primeiro, eu bebo um copo de água.")
        let scenario = makeScenario(script: portuguese)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.writer.lastRewrite?.context.sourceLanguage?.languageCode?.identifier == "pt")
        // The script's own language, when it has one, is what counts.
        scenario.library.setLanguage(.thai, of: portuguese.id)
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.writer.lastRewrite?.context.sourceLanguage?.languageCode?.identifier == "th")
    }

    @Test func stoppingAnAIToolIsNotAnErrorToShow() async {
        let scenario = makeScenario(script: TestData.script())
        defer { scenario.defaults.tearDown() }
        scenario.writer.error = CancellationError()
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.toast.message == nil)
        #expect(scenario.viewModel.runningTool == nil)
    }

    @Test func aLanguageProblemIsToldAsTheCreatorCanActOnIt() async {
        let scenario = makeScenario(script: TestData.script())
        defer { scenario.defaults.tearDown() }
        scenario.writer.error = ScriptAIError.unsupportedTranslation(source: "Portuguese", target: "Thai")
        await scenario.viewModel.run(.translate, language: .thai)
        #expect(scenario.toast.message?.contains("Thai") == true)
        #expect(scenario.library.scripts.count == 1)
    }

    // MARK: - Everything is free

    @Test func inMyVoiceUsesTheWholeVoice() async {
        let scenario = makeScenario(script: TestData.script())
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.inMyVoice)
        #expect(scenario.writer.lastRewrite?.tool == .inMyVoice)
        #expect(scenario.writer.lastRewrite?.context.voice?.sounds == [.casual, .confident])
    }

    @Test func hooksAreWrittenByTheModel() async {
        let script = TestData.script(text: "Old hook.\n\nBody.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.openHooks()
        #expect(scenario.writer.hooksRequested == 1)
        #expect(scenario.viewModel.sheet == .hooks)
    }

    /// What the AI writes is a draft until the creator says it is ready (the owner's call, 20/10/2026), copies too; an Ultra AI draft stays
    /// one (its fact-check reminder says so) in any language or platform.
    @Test func aTranslationOrAVersionArrivesAsADraftAndKeepsWhoDraftedIt() async {
        var script = TestData.script(title: "Habits", platform: .tiktok)
        script.draftedBy = .ultra
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.rewrittenText = "Hola."
        await scenario.viewModel.run(.translate, language: .spanish)
        await scenario.viewModel.makeVersion(for: .reels)
        let copies = scenario.library.scripts.filter { $0.id != script.id }
        #expect(copies.count == 2)
        #expect(copies.allSatisfy { !$0.isFinished && $0.draftedBy == .ultra })
    }

    /// The version is made of the words on the page, the one typed a second ago (not saved yet) included.
    @Test func aVersionIsMadeOfTheWordsOnThePage() async {
        let script = TestData.script(title: "Habits", platform: .tiktok)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.page.text = script.text + " And one more line."
        await scenario.viewModel.makeVersion(for: .reels)
        #expect(scenario.writer.lastRewrittenSource == script.text + " And one more line.")
    }

    /// A full iPhone: the copy is only in memory, and the app's own warning says so (`RootView`), never "Duplicated".
    @Test func aCopyThatCouldntBeWrittenIsNeverCalledDone() {
        let scenario = makeScenario(script: TestData.script(title: "Habits"))
        defer { scenario.defaults.tearDown() }
        scenario.repository.failsToSave = true
        scenario.viewModel.duplicate()
        #expect(scenario.library.saveFailed && scenario.library.scripts.count == 2)
        #expect(scenario.toast.message == nil)
    }

    @Test func aVersionForAnotherPlatformIsFittedToItAndSavedAsACopy() async {
        let script = TestData.script(title: "Habits", platform: .tiktok)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.writer.rewrittenText = "Short and punchy."
        await scenario.viewModel.makeVersion(for: .reels)
        let copy = scenario.library.scripts.first { $0.id != script.id }
        #expect(copy?.title == "Habits (Reels)")
        #expect(copy?.platform == .reels)
        #expect(copy?.text == "Short and punchy.")
        #expect(scenario.writer.lastRewrite?.tool == .fitToTime)
        #expect(scenario.writer.lastRewrite?.context.platform == .reels)
        #expect(scenario.writer.lastRewrite?.context.idealRange == TestData.rules.preset(for: .reels, monetizationGoals: true).idealRange)
        #expect(scenario.library.script(id: script.id)?.text == script.text)
        // It is saved, and says how far it is from the length when it is not there ("Short and punchy." is three words).
        #expect(scenario.toast.message?.hasPrefix("Reels version saved · Closer to ") == true)
        #expect(scenario.toast.kind == .cue)
    }

    @Test func aVersionThatIsStoppedLetsItsRingGo() async {
        let scenario = makeScenario(script: TestData.script(title: "Habits", platform: .tiktok))
        defer { scenario.defaults.tearDown() }
        scenario.writer.error = CancellationError()
        await scenario.viewModel.makeVersion(for: .reels)
        #expect(scenario.toast.message == nil)
        scenario.writer.error = ScriptAIError.unsupportedTranslation(source: "Portuguese", target: "Thai")
        await scenario.viewModel.makeVersion(for: .reels)
        #expect(scenario.toast.kind == .problem)
    }

    @Test func aVersionThatIsTheRightLengthIsJustSaved() async {
        let script = TestData.script(title: "Habits", platform: .tiktok)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        let range = TestData.rules.preset(for: .reels, monetizationGoals: true).idealRange
        scenario.writer.rewrittenText = (0..<ReadTime.words(for: (range.lowerBound + range.upperBound) / 2)).map { "w\($0)" }.joined(separator: " ")
        await scenario.viewModel.makeVersion(for: .reels)
        #expect(scenario.toast.message == "Reels version saved")
    }

    @Test func aToolHasNothingToWorkOnInAnEmptyScript() async {
        let script = TestData.script(title: "Blank", text: "", platform: .tiktok)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.writer.lastRewrite == nil)
        #expect(scenario.toast.message == "Write a few lines. Cue builds on them.")
    }

    @Test func destinationChangeAppliesThePreset() {
        let script = TestData.script(platform: .tiktok)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.setPlatform(.youtube)
        #expect(scenario.library.script(id: script.id)?.platform == .youtube)
        #expect(scenario.viewModel.preset.prefersStudio)
    }

    @Test func anAIToolWhileReadingSavesTheTextAndUndoPutsItBack() async {
        let script = TestData.script(text: "Calm words.", version: 1)
        let scenario = makeScenario(script: script, takeCount: 2)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.run(.moreEnergy)
        #expect(scenario.library.script(id: script.id)?.text == "Rewritten with energy!")
        // Takes were made from the old words: the new ones are a new version.
        #expect(scenario.library.script(id: script.id)?.version == 2)
        scenario.toast.action?.perform()
        #expect(scenario.library.script(id: script.id)?.text == "Calm words.")
        #expect(scenario.library.script(id: script.id)?.version == 1)
    }

    @Test func theTypeCanBeChangedAndGoesBackToGeneral() {
        let script = TestData.script(type: .list)
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.setType(.review)
        #expect(scenario.library.script(id: script.id)?.type == .review)
        scenario.viewModel.setType(nil)
        #expect(scenario.library.script(id: script.id)?.type == nil)
        #expect(scenario.viewModel.structure == ScriptStructure.generic)
    }

    @Test func aBlockPickedInTheDetailsScrollsTheReader() {
        let script = TestData.script(text: "Hook.\n\nBody.\n\nClose.")
        let scenario = makeScenario(script: script)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.sheet = .details
        scenario.viewModel.showBlock(scenario.viewModel.summaries[1])
        #expect(scenario.viewModel.sheet == nil)
        #expect(scenario.viewModel.readScrollTarget == 1)
    }
}
