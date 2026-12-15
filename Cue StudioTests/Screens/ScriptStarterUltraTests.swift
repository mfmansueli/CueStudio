//
//  ScriptStarterUltraTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Ultra AI from the dock and from Find inspiration: only when it was picked and allowed (never a silent stand-in for Apple Intelligence), without
/// Apple Intelligence's language check, with the inspiration's brief, and back on Apple Intelligence once the script is written.
@MainActor
@Suite("Script starter · Ultra AI")
struct ScriptStarterUltraTests {
    private struct Scenario {
        let starter: ScriptStarter
        let library: ScriptLibraryService
        let presentation: PresentationService
        let ideaDraft: IdeaDraftService
        let transition: IdeaTransitionService
        let writer: FakeScriptWriter
        let ultra: FakeUltraScriptWriter
        let toast: ToastService
        let defaults: TestDefaults
    }

    private func makeScenario(ultraReady: Bool = true) -> Scenario {
        let defaults = TestDefaults()
        let library = ScriptLibraryService(repository: FakeScriptRepository(), now: { TestData.now })
        let presentation = PresentationService()
        let ideaDraft = IdeaDraftService()
        let transition = IdeaTransitionService()
        transition.speed = 0.001
        let writer = FakeScriptWriter()
        let ultra = FakeUltraScriptWriter()
        ultra.isReady = ultraReady
        let toast = ToastService()
        let starter = ScriptStarter(
            library: library, profile: CreatorProfileService(defaults: defaults.defaults),
            languages: TestData.languages(defaults: defaults.defaults), presentation: presentation, ideaDraft: ideaDraft,
            transition: transition, writer: writer, ultra: ultra, toast: toast
        )
        return Scenario(
            starter: starter, library: library, presentation: presentation, ideaDraft: ideaDraft, transition: transition, writer: writer,
            ultra: ultra, toast: toast, defaults: defaults
        )
    }

    @Test func ultraIsOfferedOnlyWhereItIs() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        #expect(scenario.starter.offersUltra)
        scenario.ultra.isAvailable = false
        #expect(!scenario.starter.offersUltra)
        let plain = ScriptStarter(
            library: scenario.library, profile: CreatorProfileService(defaults: scenario.defaults.defaults),
            languages: TestData.languages(defaults: scenario.defaults.defaults), presentation: scenario.presentation,
            ideaDraft: scenario.ideaDraft, transition: scenario.transition, writer: scenario.writer, toast: scenario.toast
        )
        #expect(!plain.offersUltra)
    }

    @Test func pickingUltraBeforeAllowingItStaysOnAppleIntelligence() {
        let scenario = makeScenario(ultraReady: false)
        defer { scenario.defaults.tearDown() }
        scenario.starter.choose(.ultra)
        #expect(scenario.ideaDraft.engine == .apple && !scenario.starter.writesWithUltra)
    }

    @Test func theDocksUltraIdeaGoesToUltraWithoutAppleIntelligencesLanguageCheck() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.writer.languagesNotWritten = ["th"]
        scenario.writer.writingFailureToReturn = .deviceNotSupported
        scenario.starter.choose(.ultra)
        #expect(scenario.starter.dockDrafting.isAvailable)
        scenario.ideaDraft.text = "ทำไมฉันเลิกกินกาแฟสามสิบวันแล้วชีวิตเปลี่ยนไป"
        _ = try #require(scenario.starter.write())
        #expect(scenario.presentation.scriptsPath.first?.writing?.engine == .ultra)
        #expect(scenario.transition.engine == .ultra)
    }

    @Test func revokedBeforeSendingNothingIsWrittenByEither() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.starter.choose(.ultra)
        scenario.ultra.isReady = false
        scenario.ideaDraft.text = "Carnival in Salvador"
        #expect(scenario.starter.write() == nil)
        #expect(scenario.library.scripts.isEmpty && scenario.presentation.scriptsPath.isEmpty)
        #expect(scenario.toast.message == UltraError.consentRequired.localizedDescription)
        #expect(scenario.ideaDraft.engine == .apple)
    }

    @Test func findInspirationsUltraKeepsTheBriefAndTheDocksChoice() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let brief = IdeaBrief(
            subject: "Why saving feels harder than spending", angle: "Explain one small habit that makes saving easier.",
            openingLine: "Saving isn’t just about willpower.", angleKind: "fact", topicKey: "finance"
        )
        // As Find inspiration sends it: the idea with its angle and opening line (`FindInspirationViewModel.writingText`).
        _ = try #require(scenario.starter.write(idea: brief.composerText, brief: brief, engine: .ultra))
        let request = try #require(scenario.presentation.scriptsPath.first?.writing)
        #expect(request.engine == .ultra && request.brief?.angle == brief.angle)
        #expect(scenario.ideaDraft.engine == .apple)
    }

    /// A Script Language variant goes to Ultra as it was picked and is the script's language once saved, read back from disk; on Auto-detect
    /// Ultra gets the iPhone's variant and the script keeps no language (each tool works the variant out again).
    @Test func aPickedVariantIsTheUltraScriptsLanguageAfterItIsSaved() throws {
        for picked in [CueLanguage.portuguesePortugal, .frenchCanada, nil] {
            let scenario = makeScenario()
            defer { scenario.defaults.tearDown() }
            let languages = TestData.languages(defaults: scenario.defaults.defaults, systemLanguages: ["pt-PT"])
            languages.scriptLanguage = picked
            let starter = ScriptStarter(
                library: scenario.library, profile: CreatorProfileService(defaults: scenario.defaults.defaults), languages: languages,
                presentation: scenario.presentation, ideaDraft: scenario.ideaDraft, transition: scenario.transition, writer: scenario.writer,
                ultra: scenario.ultra, toast: scenario.toast
            )
            let id = try #require(starter.write(idea: "Porque deixei de comprar água engarrafada", engine: .ultra))
            let asked = try #require(scenario.presentation.scriptsPath.first?.writing)
            #expect(asked.engine == .ultra && asked.language == picked ?? .portugueseBrazil, "\(String(describing: picked))")
            #expect(asked.languageVariant?.region?.identifier == (picked == nil ? "PT" : nil), "\(String(describing: picked))")
            let script = try #require(scenario.library.scripts.first { $0.id == id })
            let reopened = try JSONDecoder().decode(Script.self, from: JSONEncoder().encode(script))
            #expect(reopened.language == picked, "\(String(describing: picked))")
        }
    }

    @Test func draftItNowStaysWithAppleIntelligenceWhateverTheDockPicked() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.starter.choose(.ultra)
        _ = try #require(scenario.starter.write(idea: "Why saving feels harder than spending", engine: .apple))
        #expect(scenario.presentation.scriptsPath.first?.writing?.engine == .apple)
    }

    @Test func theWritersPickStaysForTheNextIdea() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.starter.choose(.ultra)
        scenario.ideaDraft.text = "Carnival in Salvador"
        _ = try #require(scenario.starter.write(from: CGPoint(x: 300, y: 700)))
        await scenario.transition.contentReady()
        #expect(scenario.ideaDraft.engine == .ultra && scenario.starter.writesWithUltra)
    }

    @Test func theWritersPickIsKeptBetweenLaunches() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        #expect(IdeaDraftService(defaults: defaults.defaults).engine == .apple, "Apple Intelligence until the creator picks")
        IdeaDraftService(defaults: defaults.defaults).engine = .ultra
        #expect(IdeaDraftService(defaults: defaults.defaults).engine == .ultra)
        let draft = IdeaDraftService(defaults: defaults.defaults)
        draft.engine = .apple
        draft.clear()
        #expect(IdeaDraftService(defaults: defaults.defaults).engine == .apple)
    }

    /// Cue's server says none is left only once the star is up (a reinstall keeps the server's count while this iPhone's says 3; Pro on a
    /// second iPhone): the star falls and the answer is the one Cue gives when the count is known before sending, Cue Pro on the free plan,
    /// and the next idea goes to Apple Intelligence (QA 15/12/2026: only a toast, with the writer still on Ultra AI).
    @Test func noScriptsLeftOnTheServerOffersCueProOnceTheStarFalls() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.ultra.scriptsLeft = 3
        scenario.ultra.membership = .free
        scenario.starter.choose(.ultra)
        scenario.ideaDraft.text = "Carnival in Salvador"
        _ = try #require(scenario.starter.write())
        // The page asked; the server's count came back with none left, and the script failed.
        scenario.ultra.scriptsLeft = 0
        scenario.transition.fail(saying: UltraError.noScriptsLeft.localizedDescription)
        #expect(scenario.presentation.paywall == .ultra)
        #expect(scenario.ideaDraft.engine == .apple)
        #expect(scenario.library.scripts.isEmpty)
    }

    /// The same on Pro: the toast says when more come.
    @Test func noScriptsLeftOnTheServerOnProSaysWhenMoreCome() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.ultra.scriptsLeft = 3
        scenario.ultra.membership = .paid
        scenario.starter.choose(.ultra)
        scenario.ideaDraft.text = "Carnival in Salvador"
        _ = try #require(scenario.starter.write())
        scenario.ultra.scriptsLeft = 0
        scenario.transition.fail(saying: UltraError.noScriptsLeft.localizedDescription)
        #expect(scenario.toast.message == String(localized: "This month’s Ultra AI scripts are used · More next month"))
        #expect(scenario.presentation.paywall == nil && scenario.ideaDraft.engine == .apple)
    }

    @Test func withNoFreeScriptsLeftCueProIsOfferedAndNothingIsWritten() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.ultra.scriptsLeft = 0
        scenario.ultra.membership = .free
        scenario.ideaDraft.text = "Carnival in Salvador"
        #expect(scenario.starter.write(engine: .ultra) == nil)
        #expect(scenario.library.scripts.isEmpty && scenario.presentation.scriptsPath.isEmpty)
        #expect(scenario.presentation.paywall == .ultra && scenario.ideaDraft.engine == .apple)
    }

    @Test func onProTheToastSaysWhenMoreCome() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.ultra.scriptsLeft = 0
        scenario.ultra.membership = .paid
        scenario.starter.choose(.ultra)
        #expect(scenario.ideaDraft.engine == .apple)
        scenario.starter.showUltraUsedUp()
        #expect(scenario.presentation.paywall == nil)
        #expect(scenario.toast.message == "This month’s Ultra AI scripts are used · More next month")
    }

    @Test func anAppleIntelligenceScriptCountsTowardsTheInvitation() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.ideaDraft.text = "Carnival in Salvador"
        _ = try #require(scenario.starter.write(from: CGPoint(x: 300, y: 700)))
        await scenario.transition.contentReady()
        #expect(scenario.ultra.aiUses == 1)
    }

    @Test func theDisclosureShowsTheDocksIdeaOrAPlaceholder() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        #expect(scenario.starter.ultraPreview().draft.prompt.contains(String(localized: "[Your idea, exactly as you type it]")))
        scenario.ideaDraft.text = "Carnival in Salvador"
        #expect(scenario.starter.ultraPreview().draft.prompt.contains("\"\"\"\nCarnival in Salvador\n\"\"\""))
    }
}
