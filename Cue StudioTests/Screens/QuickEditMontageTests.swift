//
//  QuickEditMontageTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Montage in Quick edit: copies carry what plays on them, a new order takes texts along, other
/// takes join by linking their file, captions come from each recording, and photos and videos
/// overlap up to three at a time in the order they stack.
@MainActor
@Suite("Quick edit montage")
struct QuickEditMontageTests {
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let editor: FakeTakeEditor
        let player: FakeEditPlayback
        let toast: ToastService
        let other: Take
    }

    private func makeScenario(editor: FakeTakeEditor = FakeTakeEditor()) async -> Scenario {
        let script = TestData.script(text: "Okay, real talk.")
        var take = TestData.take(scriptID: script.id, number: 3)
        take.duration = 64
        let other = TestData.take(scriptID: nil, title: "B-roll walk", number: 1)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take, other]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let player = FakeEditPlayback()
        let toast = ToastService()
        let viewModel = QuickEditViewModel(
            take: takes.takes.first { $0.id == take.id } ?? takes.takes[0], takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: toast, player: player,
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        return Scenario(viewModel: viewModel, editor: editor, player: player, toast: toast, other: other)
    }

    private func photo() -> ImportedMedia {
        ImportedMedia(kind: .photo, fileName: "photo-\(UUID().uuidString).jpg", aspect: 1, duration: nil)
    }

    /// A file where the library keeps `take`'s video, so it can be linked.
    private func writeVideo(of take: Take, in viewModel: QuickEditViewModel) throws -> URL {
        let url = viewModel.takes.videoURL(for: take)
        try Data("video".utf8).write(to: url)
        return url
    }

    // MARK: - Copies and order

    @Test func reorderNeedsMoreThanOneClip() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.perform(.selectClipAtPlayhead)
        #expect(viewModel.toolbarItems.first { $0.id == "reorder" }?.style == .dimmed)
        viewModel.perform(.reorderClips)
        #expect(viewModel.sheet == nil)
        #expect(scenario.toast.message == "Split or add a clip to reorder")
    }

    @Test func reorderOpensTheClipsInPlayOrderPaused() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.currentTime = 32
        viewModel.clips.splitClip()
        viewModel.perform(.selectClipAtPlayhead)
        #expect(viewModel.toolbarItems.first { $0.id == "reorder" }?.style == .normal)
        scenario.player.play()
        viewModel.perform(.reorderClips)
        #expect(viewModel.sheet == .clipOrder)
        #expect(!scenario.player.isPlaying)
        // Holding a clip on the timeline opens the same list.
        viewModel.sheet = nil
        viewModel.clips.openClipOrder()
        #expect(viewModel.sheet == .clipOrder)
    }

    @Test func aCopiedSectionGetsItsOwnTextsInOneStep() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.currentTime = 32
        viewModel.clips.splitClip()
        scenario.player.currentTime = 5
        viewModel.overlays.addText(.title)
        let steps = viewModel.document.history.past.count
        viewModel.clips.duplicateClip(viewModel.edit.timeline.segments[0].id)
        #expect(viewModel.document.history.past.count == steps + 1)
        #expect(viewModel.edit.timeline.segments.count == 3)
        #expect(viewModel.edit.texts.count == 2)
        let ids = Set(viewModel.edit.texts.map(\.id))
        #expect(ids.count == 2)
        // Each on its own section: at 5 s, and at 5 s into the copy.
        let spans = viewModel.textBars.map(\.span.start).sorted()
        let copyStart = viewModel.edit.timeline.editedStart(ofSegmentAt: 1)
        #expect(spans == [5, copyStart + 5])
        viewModel.undo()
        #expect(viewModel.edit.timeline.segments.count == 2)
        #expect(viewModel.edit.texts.count == 1)
    }

    @Test func aMovedSectionTakesItsTextAlong() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.currentTime = 32
        viewModel.clips.splitClip()
        scenario.player.currentTime = 40
        viewModel.overlays.addText(.hook)
        viewModel.clips.moveSection(from: 1, to: 0)
        // The section that started at 32 s now starts the edit: the text is 8 s in.
        #expect(abs((viewModel.textBars.first?.span.start ?? 0) - 8) < 0.001)
        #expect(viewModel.edit.timeline.isArranged)
    }

    // MARK: - Other takes

    /// Add photo or video › Insert as clip offers the creator's other takes, never the one being edited.
    @Test func theOtherTakesAreOfferedAsClips() async {
        let scenario = await makeScenario()
        let offered = scenario.viewModel.clips.addableTakes.map(\.id)
        #expect(offered.contains(scenario.other.id))
        #expect(!offered.contains(scenario.viewModel.take.id))
    }

    /// A take recorded over a background (a photo behind the creator) brings it along, with a photo of its own that stays if that
    /// take is deleted; the edited take's background doesn't change, and one Undo takes both back.
    @Test func anAddedTakeKeepsTheBackgroundItWasRecordedWith() async throws {
        let editor = FakeTakeEditor()
        editor.duration = 12
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        let original = try writeVideo(of: scenario.other, in: viewModel)
        defer { try? FileManager.default.removeItem(at: original) }
        let (photo, photoURL) = try EditMediaFiles.newFile(pathExtension: "jpg")
        try Data("photo".utf8).write(to: photoURL)
        defer { EditMediaFiles.remove([photo]) }
        var other = scenario.other
        var recipe = TakeEdit(sourceDuration: 12, aspect: .portrait)
        var behind = BackgroundEffect()
        behind.style = .image
        behind.imageFileName = photo
        recipe.setBackground(behind, for: nil)
        other.edit = recipe
        scenario.player.seek(to: 12)
        let steps = viewModel.document.history.past.count
        await viewModel.clips.addClip(from: other)
        let source = try #require(viewModel.edit.sources.first)
        let clip = try #require(viewModel.edit.timeline.segments.first { $0.sourceID == source.id })
        let shown = try #require(viewModel.edit.background(for: clip))
        defer { EditMediaFiles.remove([source.fileName, shown.imageFileName ?? ""]) }
        #expect(shown.style == .image)
        #expect(shown.imageFileName != photo)
        #expect(EditMediaFiles.exists(shown.imageFileName ?? ""))
        #expect(viewModel.edit.background(for: nil as UUID?) == nil)
        #expect(viewModel.document.history.past.count == steps + 1)
        viewModel.undo()
        #expect(viewModel.edit.backgrounds.isEmpty)
    }

    @Test func anotherTakeJoinsByLinkingItsFileAndLeavesWithoutDeletingIt() async throws {
        let editor = FakeTakeEditor()
        editor.duration = 12
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        let original = try writeVideo(of: scenario.other, in: viewModel)
        defer { try? FileManager.default.removeItem(at: original) }
        // At the end: it goes after the take.
        scenario.player.seek(to: 12)
        await viewModel.clips.addClip(from: scenario.other)
        let source = try #require(viewModel.edit.sources.first)
        defer { EditMediaFiles.remove([source.fileName]) }
        #expect(source.takeID == scenario.other.id)
        #expect(EditMediaFiles.exists(source.fileName))
        #expect(viewModel.edit.timeline.segments.last?.sourceID == source.id)
        #expect(viewModel.edit.mediaFileNames.contains(source.fileName))
        #expect(viewModel.clips.clipList.last?.title == "B-roll walk · Take 1")

        let section = try #require(viewModel.edit.timeline.segments.last?.id)
        viewModel.clips.deleteClip(section)
        #expect(viewModel.edit.timeline.segments.count == 1)
        #expect(FileManager.default.fileExists(atPath: original.path(percentEncoded: false)))
    }

    /// A clip goes in between two others, at the cut nearest the playhead, never inside one: where the sheet says before the pick, picked,
    /// with the playhead on its start and a toast that says which clip it became. One more after it goes after it, not before.
    @Test func anAddedClipGoesInAtTheNearestCutAndTheNextOneAfterIt() async throws {
        let editor = FakeTakeEditor()
        editor.duration = 12
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        let original = try writeVideo(of: scenario.other, in: viewModel)
        defer { try? FileManager.default.removeItem(at: original) }
        // The take is 12 s here (the fake editor's length): cut at 6 s.
        scenario.player.seek(to: 6)
        viewModel.perform(.selectClipAtPlayhead)
        viewModel.perform(.splitClip)
        viewModel.selection = nil
        for (time, note) in [
            (0, "Goes in at 00:00.0, before clip 1"), (2.5, "Goes in at 00:00.0, before clip 1"), (4, "Goes in at 00:06.0, before clip 2"),
            (6, "Goes in at 00:06.0, before clip 2"), (8, "Goes in at 00:06.0, before clip 2"), (12, "Goes in at the end, at 00:12.0"),
        ] {
            scenario.player.seek(to: time)
            #expect(viewModel.clips.insertionNote == note, "at \(time) s")
        }
        scenario.player.seek(to: 4)
        await viewModel.clips.addClip(from: scenario.other)
        let source = try #require(viewModel.edit.sources.first)
        defer { EditMediaFiles.remove(Set(viewModel.edit.sources.map(\.fileName))) }
        let segments = viewModel.edit.timeline.segments
        #expect(segments.count == 3)
        #expect(segments[0].sourceEnd == 6 && segments[2].sourceStart == 6)
        #expect(segments[1].sourceID == source.id)
        #expect(viewModel.selection == .clip(segments[1].id))
        #expect(scenario.player.currentTime == 6)
        #expect(scenario.toast.message?.hasPrefix("B-roll walk · Take 1 added as clip 2, at 00:06.0 · the video is") == true)
        // The new clip is picked, the playhead on its start: the next one goes after it.
        #expect(viewModel.clips.insertionNote.hasSuffix("before clip 3"))
        await viewModel.clips.addClip(from: scenario.other)
        let after = viewModel.edit.timeline.segments
        #expect(after.count == 4 && after[1].id == segments[1].id)
        #expect(viewModel.selection == .clip(after[2].id))
        // A clip picked somewhere else doesn't count: the playhead says where.
        viewModel.selection = .clip(after[0].id)
        scenario.player.seek(to: viewModel.edit.editedDuration)
        #expect(viewModel.clips.insertionNote.hasPrefix("Goes in at the end"))
    }

    /// A photo or video laid over the video starts at the playhead: the sheet says so, and how long, before the pick.
    @Test func theSheetSaysWhereAnOverlayLandsBeforeThePick() async {
        let scenario = await makeScenario()
        scenario.player.currentTime = 7
        #expect(scenario.viewModel.overlays.insertionNote == "Starts at 00:07.0 · a photo stays 3 s, a video plays its length")
        scenario.viewModel.overlays.addMedia(photo())
        #expect(scenario.toast.message == "Photo added at 00:07.0")
    }

    @Test func captionsListenToEveryRecordingTheMontagePlays() async throws {
        let editor = FakeTakeEditor()
        editor.duration = 12
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        let original = try writeVideo(of: scenario.other, in: viewModel)
        defer { try? FileManager.default.removeItem(at: original) }
        await viewModel.clips.addClip(from: scenario.other)
        let source = try #require(viewModel.edit.sources.first)
        defer { EditMediaFiles.remove([source.fileName]) }
        viewModel.captions.makeCaptions()
        await viewModel.jobs.finished(.captions)
        #expect(editor.captionRequests == 2)
        #expect(Set(viewModel.edit.captions.map(\.sourceID)) == [nil, source.id])
        #expect(viewModel.edit.sourceTranscripts.first?.sourceID == source.id)
        // Each recording's line shows where that recording plays.
        #expect(viewModel.edit.editedCaptions.count == 2)
    }

    /// A clip in a language none of the likely ones understood gets no lines, and the creator is told instead of finding out.
    @Test func aClipInALanguageNobodyUnderstoodIsSaid() async throws {
        let editor = FakeTakeEditor()
        editor.duration = 12
        editor.captionOutcomeOfOthers = .unavailable(.unknownLanguage)
        let scenario = await makeScenario(editor: editor)
        let viewModel = scenario.viewModel
        let original = try writeVideo(of: scenario.other, in: viewModel)
        defer { try? FileManager.default.removeItem(at: original) }
        await viewModel.clips.addClip(from: scenario.other)
        let source = try #require(viewModel.edit.sources.first)
        defer { EditMediaFiles.remove([source.fileName]) }
        viewModel.captions.makeCaptions()
        await viewModel.jobs.finished(.captions)
        #expect(Set(viewModel.edit.captions.map(\.sourceID)) == [nil])
        #expect(viewModel.captions.captionState == .clipsLeftOut)
        #expect(viewModel.captions.captionState.message != nil)
    }

    /// A video from Files takes its turn after what is being brought in, and its part is asked for only once nothing else is open.
    @Test func aVideoFromFilesWaitsItsTurnAndNeverTakesAnotherSheetsPlace() async {
        let viewModel = await makeScenario().viewModel
        viewModel.session.isImportingMedia = true
        let adding = Task { await viewModel.addVideoFile(at: URL(filePath: "/clip.mov")) }
        try? await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.sheet == nil)
        viewModel.sheet = .clipOrder
        viewModel.session.isImportingMedia = false
        try? await Task.sleep(for: .seconds(1))
        #expect(viewModel.sheet == .clipOrder)
        viewModel.sheet = nil
        await adding.value
        #expect(viewModel.sheet == .media)
        guard case .picked(let pick) = viewModel.overlays.mediaSheetOpening else {
            Issue.record("The video's part isn't what the sheet opens on")
            return
        }
        #expect(pick.imported.fileName == "file.mov")
    }

    /// The recorder just closed takes a moment to let go of the camera: one opened meanwhile would have it stopped under it.
    @Test func cameraAskedForAgainWaitsForTheLastOneToLetGo() async {
        let viewModel = await makeScenario().viewModel
        viewModel.addClip(from: .camera)
        viewModel.clips.recorderHoldsCamera = true
        viewModel.clips.recorder = nil
        viewModel.addClip(from: .camera)
        #expect(viewModel.clips.recorder == nil)
        viewModel.recorderGone()
        #expect(viewModel.clips.recorder?.editedTakeID == viewModel.take.id)
        viewModel.clips.recorder = nil
        viewModel.recorderGone()
        #expect(viewModel.clips.recorder == nil)
    }

    @Test func aCopiedSectionShowsItsCaptionsAgain() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.captions.makeCaptions()
        await viewModel.jobs.finished(.captions)
        viewModel.clips.duplicateSection(viewModel.edit.timeline.segments[0].id)
        let instances = viewModel.edit.editedCaptionInstances
        #expect(instances.count == 2)
        #expect(Set(instances.map(\.line.id)).count == 2)
        #expect(Set(instances.map(\.cueID)) == [viewModel.edit.captions[0].id])
        // Picking the copy's line picks the line both show.
        viewModel.tapTimeline(.item(.caption, viewModel.timelineInput(heightClass: .regular).captions[1].id))
        #expect(viewModel.selectedCaptionID == viewModel.edit.captions[0].id)
    }

    // MARK: - Overlays

    @Test func upToThreePhotosOrVideosShowAtOnce() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.currentTime = 10
        for _ in 0..<3 { viewModel.overlays.addMedia(photo()) }
        #expect(viewModel.edit.media.count == 3)
        #expect(viewModel.edit.media.map(\.stackOrder) == [0, 1, 2])
        viewModel.overlays.addMedia(photo())
        #expect(viewModel.edit.media.count == 3)
        #expect(scenario.toast.message == "Max 3 photos or videos")
    }

    @Test func thePickedOneMovesUpOrDownTheStack() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.overlays.addMedia(photo())
        viewModel.overlays.addMedia(photo())
        let bottom = viewModel.edit.media[0].id
        #expect(!viewModel.overlays.canRestack(bottom, up: false))
        viewModel.overlays.restack(bottom, up: true)
        #expect(viewModel.edit.media.first { $0.id == bottom }?.stackOrder == 1)
        viewModel.undo()
        #expect(viewModel.edit.media.first { $0.id == bottom }?.stackOrder == 0)
    }

    @Test func overlapCountsTheBusiestMoment() {
        let spans = [TimeSpan(start: 0, end: 4), TimeSpan(start: 2, end: 6), TimeSpan(start: 5, end: 9)]
        #expect(LayerLanes.peak(of: spans, within: TimeSpan(start: 0, end: 10)) == 2)
        #expect(LayerLanes.peak(of: spans, within: TimeSpan(start: 6.5, end: 8)) == 1)
    }
}
