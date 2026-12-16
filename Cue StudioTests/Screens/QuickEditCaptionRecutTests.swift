//
//  QuickEditCaptionRecutTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The captions of a format are cut for the type and the room they are drawn in (`CaptionBlocking`), so nothing shrinks to fit.
/// Whatever changes either one cuts them again in the same undo step: a text's look copied onto them, a template, a new shape
/// (and Format's Reset).
@MainActor
@Suite("Quick edit caption lines cut again when their type or room changes")
struct QuickEditCaptionRecutTests {
    private static let said = "So today I want to show you the three habits that changed my mornings and how you can start them tomorrow "
        + "without buying anything new because the best routine is the one you actually keep every single day"

    private func makeEditor(aspect: AspectRatio = .portrait, platform: Platform? = .tiktok) async -> QuickEditViewModel {
        var take = TestData.take(scriptID: nil, number: 1)
        take.duration = 30
        take.aspect = aspect
        take.platform = platform
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let words = CaptionText.words(in: Self.said).enumerated().map { index, word in
            CaptionWord(text: word, start: 1 + Double(index) * 0.3, end: 1 + Double(index) * 0.3 + 0.25)
        }
        editor.captions = [CaptionCue(words: words)]
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        return viewModel
    }

    /// Captions made and cut in two-line blocks, the longest a format makes.
    private func makeCaptions(_ viewModel: QuickEditViewModel) async {
        viewModel.captions.makeCaptions()
        await viewModel.jobs.finished(.captions)
        viewModel.captions.setCaptionFormat(.twoLines)
    }

    /// The lines that take more lines than their format allows in the type and on the frame they are drawn in now, which the
    /// renderer would shrink to fit.
    private func shrunk(_ edit: TakeEdit) -> [String] {
        guard let settings = edit.captionCollection, let format = settings.format else { return ["(no format)"] }
        let frame = CaptionBlocking.frame(widthOverHeight: edit.aspect.widthOverHeight)
        return edit.captions.compactMap { line in
            guard let measured = CaptionCollectionRenderer.measure(line.text, settings: settings, frame: frame) else { return nil }
            return measured.lines <= format.maxLines && !measured.overlong ? nil : line.text
        }
    }

    @Test func aTextsLookCopiedOntoTheCaptionsCutsThemAgain() async {
        let viewModel = await makeEditor()
        await makeCaptions(viewModel)
        #expect(shrunk(viewModel.edit).isEmpty)
        viewModel.overlays.addStyledText(.title)
        viewModel.overlays.restyleText(.font(.unbounded))
        viewModel.overlays.restyleText(.weight(.heavy))
        let steps = viewModel.document.history.past.count
        viewModel.captions.askToCopyStyleToCaptions()
        viewModel.captions.copyStyleToCaptions()
        #expect(viewModel.edit.captionCollection?.face == .unbounded)
        #expect(shrunk(viewModel.edit).isEmpty)
        #expect(CaptionText.joined(viewModel.edit.captions.map(\.text)) == Self.said)
        #expect(viewModel.document.history.past.count == steps + 1)
    }

    @Test func aTemplateKeepsTheFormatAndCutsTheLinesForItsType() async {
        let viewModel = await makeEditor()
        await makeCaptions(viewModel)
        let before = viewModel.edit
        let steps = viewModel.document.history.past.count
        viewModel.applyVideoTemplate(.boldHook)
        #expect(viewModel.captions.captionFormat == .twoLines)
        #expect(shrunk(viewModel.edit).isEmpty)
        #expect(CaptionText.joined(viewModel.edit.captions.map(\.text)) == Self.said)
        #expect(viewModel.document.history.past.count == steps + 1)
        viewModel.undo()
        #expect(viewModel.edit.captions == before.captions)
        #expect(viewModel.edit.captionCollection == before.captionCollection)
    }

    @Test func aLandscapeVideoTurnedVerticalCutsItsCaptionsForTheNarrowerFrame() async {
        let viewModel = await makeEditor(aspect: .landscape)
        await makeCaptions(viewModel)
        #expect(shrunk(viewModel.edit).isEmpty)
        let landscape = viewModel.edit.captions
        viewModel.look.setAspect(.portrait)
        #expect(shrunk(viewModel.edit).isEmpty)
        #expect(CaptionText.joined(viewModel.edit.captions.map(\.text)) == Self.said)
        // One undo step takes back the shape and the lines together.
        viewModel.undo()
        #expect(viewModel.edit.aspect == .landscape)
        #expect(viewModel.edit.captions == landscape)
    }

    @Test func formatsResetCutsTheCaptionsForTheRecordingsShape() async {
        let viewModel = await makeEditor()
        viewModel.look.setAspect(.landscape)
        await makeCaptions(viewModel)
        #expect(shrunk(viewModel.edit).isEmpty)
        viewModel.look.resetFormat()
        #expect(viewModel.edit.aspect == .portrait)
        #expect(shrunk(viewModel.edit).isEmpty)
    }
}
