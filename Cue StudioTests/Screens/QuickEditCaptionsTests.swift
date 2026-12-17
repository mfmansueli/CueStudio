//
//  QuickEditCaptionsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Captions in Quick edit: made from the voice with or without a script, stoppable, never invented
/// when nothing can be heard, asking before replacing corrected lines, and corrected line by line
/// as undo steps.
@MainActor
@Suite("Quick edit captions")
struct QuickEditCaptionsTests {
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let editor: FakeTakeEditor
        let player: FakeEditPlayback
        let toast: ToastService
    }

    private func makeScenario(
        script: Script? = TestData.script(text: "Okay, real talk."), editor: FakeTakeEditor = FakeTakeEditor(),
        languages: LanguageService? = nil, edit: TakeEdit? = nil
    ) async -> Scenario {
        var take = TestData.take(scriptID: script?.id, number: 3)
        take.duration = 64
        if let edit { take.edit = edit }
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: script.map { [$0] } ?? []))
        library.load()
        let player = FakeEditPlayback()
        let toast = ToastService()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: toast, player: player,
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
            speechLanguage: { languages?.captionRequest(for: $0) ?? SpeechLanguageRequest.script($0) },
            languageConflict: { languages?.languageConflict(for: $0) }
        )
        await viewModel.prepare()
        return Scenario(viewModel: viewModel, editor: editor, player: player, toast: toast)
    }

    // MARK: - Language

    /// Captions and Clean Up hear the take in the script's language, even when Voice Following
    /// listens in another one, and Captions say so until a language is picked.
    @Test func captionsListenInTheScriptsLanguageAndSaySoWhenVoiceFollowingDiffers() async {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let languages = TestData.languages(defaults: defaults.defaults)
        languages.voiceFollowingLanguage = .english
        let script = TestData.script(text: "Esses são três hábitos.", language: .portugueseBrazil)
        let scenario = await makeScenario(script: script, languages: languages)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        #expect(scenario.editor.captionLanguage == .language(.portugueseBrazil))
        #expect(viewModel.captions.captionLanguageConflict == SpeechLanguageConflict(voiceFollowing: .english, captions: .portugueseBrazil))
        viewModel.captions.setCaptionLanguage(.english)
        #expect(viewModel.captions.captionLanguageConflict == nil)
    }

    @Test func noNoteWhenVoiceFollowingListensInTheScriptsLanguage() async {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let languages = TestData.languages(defaults: defaults.defaults)
        let script = TestData.script(text: "Esses são três hábitos.", language: .portugueseBrazil)
        let scenario = await makeScenario(script: script, languages: languages)
        #expect(scenario.viewModel.captions.captionLanguageConflict == nil)
        #expect(scenario.viewModel.captions.captionSpeechLanguage == .language(.portugueseBrazil))
    }

    /// A language picked by mistake and undone: the lines come back, and so does what they were heard in, so the chip, a
    /// translation and Edit by text read the take's own words again, not the other language's. Redo brings the pick back whole, and
    /// so do lines deleted after it and brought back.
    @Test func undoingALanguagePickBringsBackWhatTheLinesWereHeardIn() async throws {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let english = viewModel.edit.captions
        #expect(viewModel.captions.captionLanguageLabel == "Auto · English")
        let words = [
            CaptionWord(text: "Tá,", start: 0, end: 0.3), CaptionWord(text: "papo", start: 0.35, end: 0.6), CaptionWord(text: "reto.", start: 0.65, end: 1),
        ]
        editor.captionOutcome = .captions([CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: "pt"))
        viewModel.captions.setCaptionLanguage(.portugueseBrazil)
        await finish(viewModel)
        #expect(viewModel.edit.captionTranscript?.languageCode == "pt")
        #expect(viewModel.edit.captions.map(\.text) == ["Tá, papo reto."])

        viewModel.undo()
        #expect(viewModel.edit.captionLanguage == nil)
        #expect(viewModel.edit.captions == english)
        #expect(viewModel.edit.captionTranscript?.languageCode == "en", "the transcript the English lines were made from")
        #expect(viewModel.edit.captionTranscript?.words.map(\.text) == ["Okay,", "real", "talk."])
        #expect(viewModel.captions.captionLanguageLabel == "Auto · English")
        #expect(viewModel.captions.captionSourceLanguage?.languageCode?.identifier == "en")

        viewModel.redo()
        #expect(viewModel.edit.captionLanguage == .portugueseBrazil)
        #expect(viewModel.edit.captions.map(\.text) == ["Tá, papo reto."])
        #expect(viewModel.edit.captionTranscript?.languageCode == "pt")
        viewModel.captions.deleteAllCaptions()
        viewModel.undo()
        #expect(viewModel.edit.captionTranscript?.languageCode == "pt", "Delete all keeps what the lines were heard in")
        viewModel.undo()
        #expect(viewModel.edit.captionTranscript?.languageCode == "en")
        #expect(editor.captionRequests == 2, "nothing is heard again: the transcripts were kept")
    }

    /// Lines made outside the editor (the review's captions after recording, an export) come with their transcript alone: a language
    /// picked over them in the editor and undone brings that transcript back too.
    @Test func undoingALanguagePickOverLinesMadeAtTheReviewBringsBackTheirTranscript() async {
        let editor = FakeTakeEditor()
        var made = TakeEdit(sourceDuration: 64, aspect: .portrait)
        made.captions = editor.captions
        made.captionTranscript = CaptionTranscript(words: editor.captions.flatMap(\.words), languageCode: "en")
        let scenario = await makeScenario(editor: editor, edit: made)
        let viewModel = scenario.viewModel
        let words = [CaptionWord(text: "Tá,", start: 0, end: 0.3), CaptionWord(text: "certo.", start: 0.35, end: 1)]
        editor.captionOutcome = .captions([CaptionCue(words: words)], transcript: CaptionTranscript(words: words, languageCode: "pt"))
        viewModel.captions.setCaptionLanguage(.portugueseBrazil)
        await finish(viewModel)
        #expect(viewModel.edit.captionTranscript?.languageCode == "pt")
        viewModel.undo()
        #expect(viewModel.edit.captionLanguage == nil)
        #expect(viewModel.edit.captionTranscript?.languageCode == "en")
        #expect(viewModel.edit.captions == editor.captions)
    }

    /// Waits for the listening started by `makeCaptions`.
    private func finish(_ viewModel: QuickEditViewModel) async {
        await viewModel.jobs.finished(.captions)
    }

    // MARK: - A support's voice

    /// A video over the take whose voice is being listened to is replaced meanwhile: the old video's words never come in on the
    /// new one. Turned off while listening: it stops, and no line comes in either.
    @Test func aSupportsVoiceReplacedOrTurnedOffWhileListeningBringsNoLines() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        #expect(!viewModel.edit.captions.isEmpty)
        var media = MediaOverlay(kind: .video, fileName: "talk.mov", aspect: 1, mediaDuration: 8, span: TimeSpan(start: 4, end: 7))
        media.hasSound = true
        viewModel.change { $0.media = [media] }
        editor.whileCaptioning = {
            let other = ImportedMedia(kind: .video, fileName: "other.mov", aspect: 1, duration: 8, hasSound: true)
            viewModel.overlays.replaceMedia(media.id, with: MediaPick(other))
        }
        viewModel.captions.setCaptionsItsVoice(media.id, true)
        await finish(viewModel)
        #expect(viewModel.edit.captions.allSatisfy { $0.sourceID != media.id })
        #expect(viewModel.edit.media.first?.fileName == "other.mov")
        #expect(viewModel.edit.media.first?.captionsItsVoice == nil)
        #expect(viewModel.captions.captionState == .idle)
        editor.whileCaptioning = { viewModel.captions.setCaptionsItsVoice(media.id, false) }
        viewModel.captions.setCaptionsItsVoice(media.id, true)
        await finish(viewModel)
        #expect(viewModel.edit.captions.allSatisfy { $0.sourceID != media.id })
        #expect(viewModel.edit.media.first?.captionsItsVoice == nil)
        #expect(!viewModel.captions.captionState.isWorking)
    }

    // MARK: - Making captions

    @Test func newStylesAndAdjustmentsDoNotTranscribeAndUndoTogether() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let initial = viewModel.edit.captionCollection
        viewModel.captions.pickCaptionTheme(.pop)
        #expect(viewModel.edit.captionCollection?.theme == .pop)
        #expect(scenario.editor.captionScript == nil)
        viewModel.undo()
        #expect(viewModel.edit.captionCollection == initial)
        viewModel.captions.pickCaptionTheme(.clean)
        #expect(viewModel.edit.captionCollection?.followsWords == false)
        viewModel.captions.updateCaptionSettings {
            $0.sizeScale = 1.2
            $0.accent = .peach
        }
        #expect(scenario.editor.captionScript == nil)
        viewModel.captions.resetCaptionTheme()
        var expected = CaptionSettings(theme: .clean)
        expected.safeMargins = viewModel.captions.captionSafeMargins
        #expect(viewModel.edit.captionCollection == expected)
    }

    @Test func captionsComeFromTheVoiceAsOneUndoStep() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let steps = viewModel.document.history.past.count
        viewModel.captions.makeCaptions()
        #expect(viewModel.captions.captionState.isWorking)
        await finish(viewModel)
        #expect(viewModel.captions.captionState == .idle)
        #expect(viewModel.edit.captions.map(\.text) == ["Okay, real talk."])
        #expect(viewModel.edit.captions[0].hasWordTiming)
        #expect(viewModel.edit.captionTranscript?.words.count == 3)
        #expect(viewModel.edit.showsCaptions)
        #expect(viewModel.document.history.past.count == steps + 1)
        #expect(scenario.toast.message == "1 line to check")
    }

    @Test func aTakeWithoutAScriptIsCaptionedFromItsVoice() async {
        let scenario = await makeScenario(script: nil)
        scenario.viewModel.captions.makeCaptions()
        await finish(scenario.viewModel)
        #expect(scenario.editor.captionScript == "")
        #expect(scenario.viewModel.edit.captions.count == 1)
    }

    @Test func noSpeechMakesNoLinesAndKeepsTheOnesThere() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let lines = viewModel.edit.captions
        editor.captionOutcome = .noSpeech
        viewModel.captions.setCaptionLanguage(.portugueseBrazil) // A different language cannot reuse English recognition.
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        #expect(viewModel.captions.captionState == .noSpeech)
        #expect(viewModel.edit.captions == lines)
        #expect(viewModel.captions.captionState.message == "No speech found in this take.")
    }

    @Test func aLanguageThePhoneCantHearIsSaidNeverSwapped() async throws {
        let editor = FakeTakeEditor()
        editor.captionOutcome = .unavailable(.unsupported(.thai))
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.setCaptionLanguage(.thai)
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        #expect(editor.captionLanguage == .language(.thai))
        #expect(viewModel.edit.captions.isEmpty)
        #expect(viewModel.captions.captionState == .unavailable(.unsupported(.thai)))
        #expect(viewModel.captions.captionState.message?.hasPrefix("Captions can’t listen in") == true)
        // Lines can still be written by hand.
        viewModel.captions.addCaptionAtPlayhead()
        let written = try #require(viewModel.edit.captions.first)
        #expect(written.origin == .manual)
        #expect(viewModel.selection == .caption(written.id))
        #expect(viewModel.captions.focusesCaptionField)
    }

    @Test func aTakeWithoutSoundSaysSo() async {
        let editor = FakeTakeEditor()
        editor.captionOutcome = .noAudio
        let scenario = await makeScenario(editor: editor)
        scenario.viewModel.captions.makeCaptions()
        await finish(scenario.viewModel)
        #expect(scenario.viewModel.captions.captionState == .noAudio)
    }

    @Test func aFailureCanBeTriedAgain() async {
        let editor = FakeTakeEditor()
        editor.captionFails = true
        let scenario = await makeScenario(editor: editor)
        scenario.viewModel.captions.makeCaptions()
        await finish(scenario.viewModel)
        #expect(scenario.viewModel.captions.captionState == .failed)
        #expect(scenario.viewModel.captions.captionState.canRetry)
        editor.captionFails = false
        scenario.viewModel.captions.makeCaptions()
        await finish(scenario.viewModel)
        #expect(scenario.viewModel.edit.captions.count == 1)
    }

    @Test func stoppingKeepsTheLinesAndALateResultIsDropped() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        editor.captionDelay = .seconds(5)
        viewModel.captions.makeCaptions()
        #expect(viewModel.captions.captionState.isWorking)
        viewModel.captions.cancelCaptions()
        #expect(viewModel.captions.captionState == .cancelled)
        await finish(viewModel)
        #expect(viewModel.edit.captions.isEmpty)
        #expect(viewModel.captions.captionState == .cancelled)
    }

    /// The switch turned off while new lines are being made: the lines come, and stay hidden.
    @Test func captionsHiddenWhileTheyAreRemadeStayHidden() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        #expect(viewModel.edit.showsCaptions)
        editor.captionDelay = .milliseconds(300)
        viewModel.captions.makeCaptions()
        #expect(viewModel.captions.captionState.isWorking)
        viewModel.captions.toggleCaptions()
        #expect(!viewModel.edit.showsCaptions)
        await finish(viewModel)
        #expect(!viewModel.edit.captions.isEmpty)
        #expect(!viewModel.edit.showsCaptions, "the switch the creator turned off stays off")
        // And turned back on while working, they show.
        viewModel.captions.makeCaptions()
        viewModel.captions.toggleCaptions()
        await finish(viewModel)
        #expect(viewModel.edit.showsCaptions)
    }

    @Test func changingTheLanguageStopsListeningInTheOldOne() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        editor.captionDelay = .seconds(5)
        viewModel.captions.makeCaptions()
        viewModel.captions.setCaptionLanguage(.portugueseBrazil)
        await finish(viewModel)
        // The English result never lands on the Portuguese choice.
        #expect(viewModel.edit.captions.isEmpty)
        #expect(viewModel.edit.captionLanguage == .portugueseBrazil)
        #expect(viewModel.captions.captionState == .idle)
    }

    @Test func correctedLinesAreOnlyReplacedAfterAsking() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let id = viewModel.edit.captions[0].id
        viewModel.captions.setCaptionText(id, "Okay, REAL talk.")
        viewModel.captions.makeCaptions()
        #expect(viewModel.captions.confirmsCaptionReplacement)
        #expect(editor.captionRequests == 1)
        #expect(viewModel.edit.captions[0].text == "Okay, REAL talk.")

        viewModel.captions.makeCaptions(replacingRevised: true)
        await finish(viewModel)
        #expect(editor.captionRequests == 1) // Regroup the saved recognition, don't listen again.
        #expect(viewModel.edit.captions[0].text == "Okay, real talk.")
    }

    @Test func theLanguagePickedForTheTakeIsTheOneHeard() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        scenario.viewModel.captions.setCaptionLanguage(.japanese)
        scenario.viewModel.captions.makeCaptions()
        await finish(scenario.viewModel)
        #expect(editor.captionLanguage == .language(.japanese))
        scenario.viewModel.captions.setCaptionLanguage(nil)
        scenario.viewModel.captions.makeCaptions(replacingRevised: true)
        await finish(scenario.viewModel)
        #expect(scenario.viewModel.edit.captionTranscript?.languageCode == "en")
        #expect(editor.captionRequests == 1) // The fake returned English; automatic reuses that result.
    }

    /// What was heard by an older way (one language for the whole take) is heard again, so a take
    /// with an English opening and a Portuguese rest is not stuck with the old, wrong words.
    @Test func aTranscriptHeardTheOldWayIsHeardAgainAndANewOneIsReused() async {
        let editor = FakeTakeEditor()
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        #expect(editor.captionRequests == 1)
        viewModel.captions.makeCaptions(replacingRevised: true)
        await finish(viewModel)
        #expect(editor.captionRequests == 1)
        // The way before this one only guessed the language of takes without a script: this one has it.
        viewModel.updateFindings { $0.captionTranscript?.version = 2 }
        viewModel.captions.makeCaptions(replacingRevised: true)
        await finish(viewModel)
        #expect(editor.captionRequests == 1)
        viewModel.updateFindings { $0.captionTranscript?.version = nil }
        viewModel.captions.makeCaptions(replacingRevised: true)
        await finish(viewModel)
        #expect(editor.captionRequests == 2)
    }

    // MARK: - Correcting

    @Test func aCorrectionKeepsTheVoicesTimesAndTheOriginal() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let line = viewModel.edit.captions[0]
        viewModel.beginChange()
        viewModel.captions.setCaptionText(line.id, "Okay, real talk")
        viewModel.captions.setCaptionText(line.id, "Okay, real talk!")
        viewModel.endChange()
        let fixed = viewModel.edit.captions[0]
        #expect(fixed.text == "Okay, real talk!")
        #expect(fixed.words.map(\.start) == line.words.map(\.start))
        #expect(fixed.isRevised)
        // What was heard stays as it was heard.
        #expect(CaptionText.joined(viewModel.edit.captionTranscript?.words.map(\.text) ?? []) == "Okay, real talk.")
        viewModel.undo()
        #expect(viewModel.edit.captions[0].text == "Okay, real talk.")
    }

    @Test func correctingALineKeepsTheStyleAndTheWordHighlight() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        viewModel.captions.pickCaptionTheme(.pop)
        viewModel.captions.updateCaptionSettings { $0.accent = .peach }
        let style = viewModel.edit.captionCollection
        let line = viewModel.edit.captions[0]
        viewModel.captions.setCaptionText(line.id, "Okay, really real talk")
        viewModel.captions.setCaptionText(line.id, "Okay, so real talk")
        let fixed = viewModel.edit.captions[0]
        #expect(viewModel.edit.captionCollection == style)
        #expect(fixed.id == line.id)
        #expect(fixed.hasWordTiming)
        #expect(fixed.words.count == 4)
        viewModel.captions.nudgeCaption(line.id, edge: .end, by: -0.1)
        #expect(viewModel.edit.captionCollection == style)
        #expect(viewModel.edit.captions[0].words.count == 4)
        viewModel.captions.splitCaption(line.id, beforeWord: 2)
        #expect(viewModel.edit.captionCollection == style)
        viewModel.captions.mergeCaptionWithNext(line.id)
        #expect(viewModel.edit.captionCollection == style)
    }

    // MARK: - Line by line and clearing

    @Test func linesAreWalkedThroughOneByOneAndTheKeyboardStaysWhenAsked() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let first = viewModel.edit.captions[0].id
        viewModel.captions.splitCaption(first, beforeWord: 1)
        let lines = viewModel.captions.captionListLines
        #expect(lines.count == 2)
        #expect(viewModel.captions.captionPosition(of: lines[0].cueID)?.number == 1)
        #expect(viewModel.captions.captionPosition(of: lines[1].cueID)?.total == 2)
        #expect(viewModel.captions.neighborCaptionLine(of: lines[0].cueID, by: -1) == nil)
        #expect(viewModel.captions.goToCaptionLine(from: lines[0].cueID, by: 1, keepsTyping: true))
        #expect(viewModel.selection == .caption(lines[1].cueID))
        #expect(viewModel.captions.focusesCaptionField)
        #expect(!viewModel.captions.goToCaptionLine(from: lines[1].cueID, by: 1))
        #expect(viewModel.selection == .caption(lines[1].cueID))
        #expect(viewModel.captions.goToCaptionLine(from: lines[1].cueID, by: -1))
        #expect(viewModel.selection == .caption(lines[0].cueID))
    }

    @Test func everyLineGoesAtOnceAndUndoBringsThemBack() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        viewModel.captions.splitCaption(viewModel.edit.captions[0].id, beforeWord: 1)
        let before = viewModel.edit.captions
        viewModel.selection = .caption(before[0].id)
        viewModel.captions.deleteAllCaptions()
        #expect(viewModel.edit.captions.isEmpty)
        #expect(viewModel.selection == nil)
        #expect(scenario.toast.message == "2 lines deleted")
        #expect(scenario.toast.action?.title == "Undo")
        // The transcript of what was heard stays, so Auto captions can make them again.
        #expect(viewModel.edit.captionTranscript != nil)
        scenario.toast.action?.perform()
        #expect(viewModel.edit.captions == before)
    }

    @Test func clearingNeedsLinesAndAsksFirst() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.deleteAllCaptions()
        #expect(scenario.toast.message == nil)
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        // Captions › ••• › Delete all asks first.
        viewModel.perform(.deleteAllCaptions)
        #expect(!viewModel.edit.captions.isEmpty)
        #expect(viewModel.captions.confirmsDeletingAll)
        viewModel.captions.deleteAllCaptions()
        #expect(viewModel.edit.captions.isEmpty)
    }

    @Test func aLineKeepsTheStyleAndItsEffectsWhateverIsTypedOrWritten() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        viewModel.captions.pickCaptionTheme(.pop)
        let style = viewModel.edit.captionCollection
        let line = viewModel.edit.captions[0]
        viewModel.captions.setCaptionText(line.id, "Okay,   brand new words here ")
        let typed = viewModel.edit.captions[0]
        #expect(viewModel.edit.captionCollection == style)
        #expect(typed.shownText == "Okay, brand new words here")
        let states = CaptionCollectionRenderer.overlays(
            [typed], settings: style ?? CaptionSettings(theme: .pop), position: .bottom, frame: CGSize(width: 1080, height: 1920)
        )
        // Every word lights once, in order (a pause the voice left between two words stays plain).
        #expect(states.compactMap(\.litWord) == Array(typed.lineWords.indices))
        #expect(typed.lineWords.map(\.text) == ["Okay,", "brand", "new", "words", "here"])
    }

    @Test func splitMergeAndDeleteAreUndoable() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let id = viewModel.edit.captions[0].id
        viewModel.captions.splitCaption(id, beforeWord: 1)
        #expect(viewModel.edit.captions.map(\.text) == ["Okay,", "real talk."])
        viewModel.captions.mergeCaptionWithNext(id)
        #expect(viewModel.edit.captions.map(\.text) == ["Okay, real talk."])
        viewModel.captions.deleteCaption(id)
        #expect(viewModel.edit.captions.isEmpty)
        viewModel.undo()
        viewModel.undo()
        #expect(viewModel.edit.captions.count == 2)
    }

    @Test func nudgingALineMovesItInTheEditAndStaysInsideItsNeighbors() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        let id = viewModel.edit.captions[0].id
        viewModel.captions.nudgeCaption(id, edge: .start, by: -0.5)
        #expect(viewModel.edit.captions[0].start == 0)
        viewModel.captions.nudgeCaption(id, edge: .end, by: 0.5)
        #expect(abs(viewModel.edit.captions[0].end - 1.5) < 0.000_1)
        #expect(viewModel.edit.captions[0].isRevised)
    }

    @Test func cutsShowOnlyTheWordsStillInTheEdit() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await finish(viewModel)
        // "real" is said from 0.35 to 0.6.
        var timeline = viewModel.edit.timeline
        timeline.remove([TimeSpan(start: 0.32, end: 0.63)])
        viewModel.commit(timeline)
        let lines = viewModel.edit.editedCaptions
        #expect(lines.map(\.text) == ["Okay,", "talk."])
        #expect(lines[0].id == viewModel.edit.captions[0].id)
        #expect(lines[0].end <= lines[1].start)
        #expect(viewModel.edit.captions[0].text == "Okay, real talk.")
    }
}
