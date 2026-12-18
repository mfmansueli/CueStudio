//
//  ExportCaptionsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Captions asked for at export, on a take never captioned: heard in the take and in every other recording its edit plays (a video
/// in parts), never only in the take.
@MainActor
@Suite("Captions made at export")
struct ExportCaptionsTests {
    @MainActor
    private struct Scenario {
        let viewModel: TakeReviewViewModel
        let editor: FakeTakeEditor
        let exporter: FakeVideoExporter
        let takes: TakeLibraryService
        let toast: ToastService
        let defaults: TestDefaults
        let take: Take
        /// The other part's recording, among the edit's media; nil for a take played alone.
        let part: ClipSource?

        func tearDown() {
            defaults.tearDown()
            if let part { EditMediaFiles.remove([part.fileName]) }
        }

        /// Why the video that was saved has no captions; nil when it has them.
        var missingCaptions: String? {
            guard case .readyToTravel(let video)? = viewModel.celebration else { return "not saved" }
            return video.missingCaptions
        }

        /// The edit the last export drew.
        var exported: TakeEdit? { exporter.exports.last?.edit }
    }

    /// A take, alone or (`inParts`) followed by another part of the video, 10 s long.
    private func makeScenario(inParts: Bool) throws -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: "Okay, real talk.")
        var take = TestData.take(scriptID: script.id)
        var part: ClipSource?
        if inParts {
            let (name, url) = try EditMediaFiles.newFile(pathExtension: "mov")
            try Data("video".utf8).write(to: url)
            let source = ClipSource(fileName: name, duration: 10, title: "Part 2")
            var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
            edit.insertClips([ClipInsertion(source: source)])
            take.edit = edit
            part = source
        }
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let counter = FakeExportCountStore(count: 0)
        let quota = UsageQuotaService(counter: counter, defaults: defaults.defaults)
        let editor = FakeTakeEditor()
        let exporter = FakeVideoExporter()
        let toast = ToastService()
        let viewModel = TakeReviewViewModel(
            takeID: take.id, takes: takes, quota: quota, tier: { .free },
            exporter: exporter, photos: FakePhotoSaver(), sharing: FakeVideoSharing(),
            ledger: ExportLedgerService(store: FakeExportLedgerStore(), quota: quota), editing: editor, library: library,
            rules: TestData.rulesService(), profile: CreatorProfileService(defaults: defaults.defaults),
            preferences: PreferencesService(defaults: defaults.defaults), drafts: FakeDraftStore(), toast: toast
        )
        viewModel.burnsInCaptions = true
        return Scenario(
            viewModel: viewModel, editor: editor, exporter: exporter, takes: takes, toast: toast, defaults: defaults, take: take, part: part
        )
    }

    private func lines(_ texts: [String], from start: TimeInterval) -> CaptionOutcome {
        let lines = texts.enumerated().map { index, text in
            CaptionCue(words: [CaptionWord(text: text, start: start + Double(index), end: start + Double(index) + 0.5)])
        }
        return .captions(lines, transcript: CaptionTranscript(words: lines.flatMap(\.words), languageCode: "en"))
    }

    /// The first test of every stage: a whole take, as in 1.0.2.
    @Test func aTakePlayedAloneIsHeardOnceAsBefore() async throws {
        let scenario = try makeScenario(inParts: false)
        defer { scenario.tearDown() }
        await scenario.viewModel.save()
        #expect(scenario.editor.captionVideos == [scenario.takes.videoURL(for: scenario.take)])
        let exported = try #require(scenario.exported)
        #expect(exported.captions.map(\.text) == ["Okay, real talk."])
        #expect(exported.captions.allSatisfy { $0.sourceID == nil })
        #expect(exported.sourceTranscripts.isEmpty)
        #expect(scenario.takes.take(id: scenario.take.id)?.edit?.captions == exported.captions)
        #expect(scenario.missingCaptions == nil)
    }

    @Test func everyPartIsHeardAndKeptWithTheTake() async throws {
        let scenario = try makeScenario(inParts: true)
        defer { scenario.tearDown() }
        let part = try #require(scenario.part)
        scenario.editor.captionOutcome = lines(["One", "Two"], from: 0)
        scenario.editor.captionOutcomeOfOthers = lines(["Three"], from: 1.2)
        await scenario.viewModel.save()
        #expect(scenario.editor.captionVideos == [scenario.takes.videoURL(for: scenario.take), EditMediaFiles.url(for: part.fileName)])
        let exported = try #require(scenario.exported)
        // In the order said, each in its own recording's time: the part's line at 1.2 s of the part.
        #expect(exported.captions.map(\.text) == ["One", "Two", "Three"])
        #expect(exported.captions.map(\.sourceID) == [nil, nil, part.id])
        #expect(scenario.missingCaptions == nil)
        #expect(exported.sourceTranscripts.map(\.sourceID) == [part.id])
        // Kept with the take: the next export, and the editor, find every part's lines.
        let kept = try #require(scenario.takes.take(id: scenario.take.id)?.edit)
        #expect(kept.captions == exported.captions)
        #expect(kept.sourceTranscripts.map(\.sourceID) == [part.id])
    }

    @Test func aSilentTakeStillGetsThePartsLines() async throws {
        let scenario = try makeScenario(inParts: true)
        defer { scenario.tearDown() }
        scenario.editor.captionOutcome = .noSpeech
        scenario.editor.captionOutcomeOfOthers = lines(["Three"], from: 1)
        await scenario.viewModel.save()
        let exported = try #require(scenario.exported)
        #expect(exported.captions.map(\.sourceID) == [scenario.part?.id])
        #expect(exported.captionTranscript == nil)
        #expect(scenario.missingCaptions == nil)
    }

    @Test func noPartSpeakingSaysTheTakesReason() async throws {
        let scenario = try makeScenario(inParts: true)
        defer { scenario.tearDown() }
        scenario.editor.captionOutcome = .noSpeech
        scenario.editor.captionOutcomeOfOthers = .noSpeech
        await scenario.viewModel.save()
        #expect(scenario.exported?.captions.isEmpty == true)
        #expect(scenario.editor.captionVideos.count == 2)
        #expect(scenario.missingCaptions == "No speech to caption, so the video has none.")
    }
}
