//
//  QuickEditLanguageTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What captions and their translation know about languages: the writing system Chinese was heard in,
/// the pairs the system can't translate, and the languages a take couldn't be heard in.
@MainActor
@Suite("Quick edit languages")
struct QuickEditLanguageTests {
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let editor: FakeTakeEditor
        let availability: FakeTranslationAvailability
    }

    private func makeScenario(
        text: String = "Okay, real talk.", editor: FakeTakeEditor = FakeTakeEditor(), makesCaptions: Bool = true
    ) async -> Scenario {
        let script = TestData.script(text: text)
        var take = TestData.take(scriptID: script.id, number: 3)
        take.duration = 64
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let availability = FakeTranslationAvailability()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
            translations: availability
        )
        await viewModel.prepare()
        if makesCaptions {
            viewModel.captions.makeCaptions()
            await viewModel.jobs.finished(.captions)
        }
        return Scenario(viewModel: viewModel, editor: editor, availability: availability)
    }

    private func chineseEditor(code: String, text: String) -> FakeTakeEditor {
        let editor = FakeTakeEditor()
        let words = [CaptionWord(text: text, start: 0, end: 1)]
        editor.captionOutcome = .captions([CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: code))
        return editor
    }

    // MARK: - The language spoken

    /// A take heard in European Portuguese is never reused for Brazilian captions, nor one heard as "pt" (Brazil's, and every
    /// transcript saved before the variants) for European ones; each is reused for its own. The same for British and US English,
    /// Spain's and Mexico's Spanish. On Auto the chip names the language alone.
    @Test func aTranscriptIsReusedOnlyForItsOwnVariant() async {
        let cases: [(heard: String, own: CueLanguage, other: CueLanguage)] = [
            ("pt-PT", .portuguesePortugal, .portugueseBrazil), ("pt", .portugueseBrazil, .portuguesePortugal),
            ("en-GB", .englishUK, .english), ("es", .spanish, .spanishMexico),
        ]
        for (heard, own, other) in cases {
            let words = [CaptionWord(text: "Okay,", start: 0, end: 0.4), CaptionWord(text: "real", start: 0.4, end: 0.7)]
            let editor = FakeTakeEditor()
            editor.captionOutcome = .captions([CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: heard))
            let scenario = await makeScenario(editor: editor)
            let captions = scenario.viewModel.captions
            #expect(editor.captionRequests == 1)
            if heard == "pt-PT" { #expect(captions.captionLanguageLabel == "Auto · Português") }
            captions.setCaptionLanguage(own)
            captions.makeCaptions(replacingRevised: true)
            await scenario.viewModel.jobs.finished(.captions)
            #expect(editor.captionRequests == 1, "\(heard) is reused for \(own.rawValue)")
            captions.setCaptionLanguage(other)
            captions.makeCaptions(replacingRevised: true)
            await scenario.viewModel.jobs.finished(.captions)
            #expect(editor.captionRequests == 2, "\(heard) is heard again for \(other.rawValue)")
            #expect(editor.captionLanguage == .language(other))
        }
    }

    /// Captions heard in a regional variant translate from its language, as they did before the variants ("pt", not "pt-PT"),
    /// and are never offered their own language as a target.
    @Test func captionsHeardInAVariantTranslateFromTheirLanguage() async {
        let words = [CaptionWord(text: "Olá,", start: 0, end: 0.4), CaptionWord(text: "malta", start: 0.4, end: 0.7)]
        let editor = FakeTakeEditor()
        editor.captionOutcome = .captions([CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: "pt-PT"))
        let captions = await makeScenario(editor: editor).viewModel.captions
        #expect(captions.captionSourceLanguage == Locale.Language(languageCode: "pt"))
        #expect(!captions.translationTargets.contains { $0.languageCode == "pt" })
    }

    /// A language picked by hand is the one heard, whatever the script is in: nothing is compared and the picker keeps saying it.
    @Test func aLanguagePickedAlwaysWins() async {
        let editor = FakeTakeEditor()
        let words = [CaptionWord(text: "Beleza,", start: 0, end: 0.4), CaptionWord(text: "gente", start: 0.4, end: 0.7)]
        editor.captionOutcome = .captions([CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: "pt"))
        let scenario = await makeScenario(editor: editor, makesCaptions: false)
        let viewModel = scenario.viewModel
        viewModel.captions.setCaptionLanguage(.portugueseBrazil)
        #expect(editor.captionRequests == 0, "without lines, picking only picks")
        viewModel.captions.makeCaptions()
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionLanguage == .language(.portugueseBrazil) && editor.captionCandidates.isEmpty)
        #expect(viewModel.edit.captionLanguage == .portugueseBrazil)
        // What was heard is used again.
        viewModel.captions.makeCaptions(replacingRevised: true)
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionRequests == 1)
    }

    /// Lines heard in the wrong language are made again as soon as another is picked, with no second button to find.
    @Test func anotherLanguageWithLinesThereListensAgain() async {
        let editor = FakeTakeEditor()
        let viewModel = await makeScenario(editor: editor).viewModel
        #expect(editor.captionRequests == 1)
        viewModel.captions.setCaptionLanguage(.portugueseBrazil)
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionRequests == 2 && editor.captionLanguage == .language(.portugueseBrazil))
        #expect(viewModel.edit.captionLanguage == .portugueseBrazil)
    }

    /// Lines the creator corrected are never replaced without asking; "Keep mine" leaves the language as it was too.
    @Test func anotherLanguageAsksBeforeReplacingCorrectedLines() async {
        let editor = FakeTakeEditor()
        let viewModel = await makeScenario(editor: editor).viewModel
        viewModel.captions.setCaptionText(viewModel.edit.captions[0].id, "Okay, REAL talk.")
        viewModel.captions.setCaptionLanguage(.portugueseBrazil)
        #expect(viewModel.captions.confirmsCaptionReplacement)
        #expect(editor.captionRequests == 1 && viewModel.edit.captionLanguage == nil)
        #expect(viewModel.edit.captions[0].text == "Okay, REAL talk.")
        viewModel.captions.replaceCorrectedCaptions()
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionRequests == 2 && editor.captionLanguage == .language(.portugueseBrazil))
        #expect(viewModel.edit.captionLanguage == .portugueseBrazil)
    }

    /// Nobody understood a take: the creator is asked for the language, and picking it makes the captions, even the one already picked.
    @Test func theLanguageAskedForMakesTheCaptions() async {
        let editor = FakeTakeEditor()
        editor.captionOutcome = .unavailable(.unknownLanguage)
        let viewModel = await makeScenario(editor: editor).viewModel
        #expect(viewModel.captions.captionState == .unavailable(.unknownLanguage))
        #expect(viewModel.edit.captions.isEmpty)
        editor.captionOutcome = nil
        viewModel.captions.setCaptionLanguage(.turkish)
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionRequests == 2 && editor.captionLanguage == .language(.turkish))
        #expect(!viewModel.edit.captions.isEmpty && viewModel.edit.captionLanguage == .turkish)
    }

    /// "Try again" where a language of the script wasn't heard listens again: the words without it would only give the same lines.
    @Test func tryingAgainForAMissingLanguageListensAgain() async {
        let words = [CaptionWord(text: "Okay,", start: 0, end: 0.4), CaptionWord(text: "real", start: 0.4, end: 0.7)]
        let editor = FakeTakeEditor()
        editor.captionOutcome = .captions(
            [CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: "en", unheardLanguages: ["pt"])
        )
        let viewModel = await makeScenario(editor: editor).viewModel
        guard case .missingLanguages = viewModel.captions.captionState else {
            Issue.record("Not told: \(viewModel.captions.captionState)")
            return
        }
        viewModel.captions.retryCaptions()
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionRequests == 2)
    }

    // MARK: - The writing system Chinese was heard in

    @Test func traditionalChineseCaptionsAreTranslatedFromTraditionalNotSimplified() async {
        let scenario = await makeScenario(editor: chineseEditor(code: "zh-Hant", text: "這是改變我早晨的三個習慣。"))
        let source = scenario.viewModel.captions.captionSourceLanguage
        #expect(source?.languageCode?.identifier == "zh")
        #expect(source?.script?.identifier == "Hant")
    }

    /// A transcript kept before Chinese carried its writing system says only "zh": the lines show it.
    @Test func anOlderChineseTranscriptTakesItsWritingSystemFromTheLines() async {
        let scenario = await makeScenario(editor: chineseEditor(code: "zh", text: "這是改變我早晨的三個習慣。第一，我在看手機之前先喝一杯水。"))
        #expect(scenario.viewModel.captions.captionSourceLanguage?.script?.identifier == "Hant")
        let simplified = await makeScenario(editor: chineseEditor(code: "zh", text: "这是改变我早晨的三个习惯。第一，我在看手机之前先喝一杯水。"))
        #expect(simplified.viewModel.captions.captionSourceLanguage?.script?.identifier == "Hans")
    }

    @Test func chineseIsNeverOfferedAsATargetForChineseCaptions() async {
        let scenario = await makeScenario(editor: chineseEditor(code: "zh-Hant", text: "這是改變我早晨的三個習慣。"))
        let targets = scenario.viewModel.captions.translationTargets
        #expect(!targets.contains(.chineseSimplified) && !targets.contains(.chineseTraditional))
        #expect(targets.contains(.english))
    }

    // MARK: - A pair the system can't translate

    @Test func aPairTheSystemRefusesMidwayIsSaidNotCalledAFailure() async throws {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        await viewModel.captions.translateCaptions(to: .thai)
        let session = FakeTranslationSession()
        session.error = CaptionTranslationError.unsupportedPair
        await viewModel.captions.performTranslation(try #require(viewModel.captions.translationRequest), with: session)
        guard case .unsupported(_, let target) = viewModel.captions.translationState else {
            Issue.record("Expected an unsupported pair, got \(viewModel.captions.translationState)")
            return
        }
        #expect(target == .thai)
        #expect(viewModel.captions.translation(.thai) == nil)
    }

    @Test func anotherFailureIsStillATryAgain() async throws {
        let scenario = await makeScenario()
        await scenario.viewModel.captions.translateCaptions(to: .german)
        let session = FakeTranslationSession()
        session.error = URLError(.notConnectedToInternet)
        await scenario.viewModel.captions.performTranslation(try #require(scenario.viewModel.captions.translationRequest), with: session)
        #expect(scenario.viewModel.captions.translationState == .failed)
    }

    // MARK: - Languages a take couldn't be heard in

    @Test func captionsToldWhenALanguageOfTheScriptWasNotHeard() async {
        let editor = FakeTakeEditor()
        let words = [CaptionWord(text: "Bom", start: 0, end: 0.3), CaptionWord(text: "dia.", start: 0.35, end: 0.7)]
        editor.captionOutcome = .captions(
            [CaptionCue(words: words)],
            transcript: CaptionTranscript(words: words, languageCode: "pt", unheardLanguages: ["en"])
        )
        let scenario = await makeScenario(editor: editor)
        #expect(scenario.viewModel.captions.captionState == .missingLanguages(["en"]))
        #expect(scenario.viewModel.captions.captionState.canRetry)
        let message = scenario.viewModel.captions.captionState.message
        #expect(message?.contains(Locale.interface.localizedString(forLanguageCode: "en") ?? "English") == true)
        // The lines that were heard are still there.
        #expect(scenario.viewModel.edit.captions.count == 1)
    }

    @Test func captionsHeardInEveryLanguageSayNothingMore() async {
        let scenario = await makeScenario()
        #expect(scenario.viewModel.captions.captionState == .idle)
        #expect(scenario.viewModel.captions.captionState.message == nil)
    }

    @Test func severalMissingLanguagesAreNamedTogether() {
        let message = CaptionState.missingLanguages(["en", "es"]).message
        #expect(message?.contains(Locale.interface.localizedString(forLanguageCode: "en") ?? "") == true)
        #expect(message?.contains(Locale.interface.localizedString(forLanguageCode: "es") ?? "") == true)
    }

    @Test func aTranscriptWithoutUnheardLanguagesKeepsItsOldShape() throws {
        let transcript = CaptionTranscript(words: [CaptionWord(text: "Oi", start: 0, end: 1)], languageCode: "pt")
        let data = try JSONEncoder().encode(transcript)
        let decoded = try JSONDecoder().decode(CaptionTranscript.self, from: data)
        #expect(decoded.unheardLanguages == nil)
        // A transcript saved before the field existed still opens.
        let old = Data(#"{"words":[],"languageCode":"en"}"#.utf8)
        #expect(try JSONDecoder().decode(CaptionTranscript.self, from: old).unheardLanguages == nil)
    }
}
