//
//  QuickEditPartsOpeningTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video recorded in parts, opened the first time from Before you edit: the parts go in, in order, as where the edit starts; long
/// pauses are cut as one undo step when asked. A take opened on its own is as in 1.0.2.
@MainActor
@Suite("Quick edit: a video in parts opened")
struct QuickEditPartsOpeningTests {
    @MainActor
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let editor: FakeTakeEditor
        let drafts: FakeDraftStore
        let toast: ToastService
        let takes: TakeLibraryService
        let parts: [Take]
        let files: [URL]

        func cleanUp() {
            for file in files { try? FileManager.default.removeItem(at: file) }
            EditMediaFiles.remove(viewModel.edit.mediaFileNames.union(viewModel.importedFiles))
        }

        /// What plays, in order: each clip's take.
        var order: [UUID?] {
            viewModel.edit.timeline.segments.map { segment in
                segment.sourceID.map { id in viewModel.edit.sources.first { $0.id == id }?.takeID } ?? viewModel.take.id
            }
        }
    }

    /// Three parts of 40 s (the editor opened on the first), and a take of the second part left out.
    private func makeScenario(
        opening: (_ parts: [Take], _ leftOut: Take) -> PartsOpening?, home: Int = 0, count: Int = 3, drafts: FakeDraftStore = FakeDraftStore(),
        prepare: (_ editor: FakeTakeEditor, _ others: [URL], _ home: URL) -> Void = { _, _, _ in }
    ) async throws -> Scenario {
        let script = TestData.script(text: "One. Two. Three.")
        let parts = (1...count).map { TestData.take(scriptID: script.id, number: $0) }
        let leftOut = TestData.take(scriptID: script.id, number: count + 1)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: parts + [leftOut]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 40
        let files = parts.enumerated().filter { $0.offset != home }.map { takes.videoURL(for: $0.element) }
        for file in files { try Data("video".utf8).write(to: file) }
        prepare(editor, files, takes.videoURL(for: parts[home]))
        let toast = ToastService()
        let viewModel = QuickEditViewModel(
            take: try #require(takes.takes.first { $0.id == parts[home].id }), takes: takes, library: library, editing: editor,
            drafts: drafts, toast: toast, player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
            parts: opening(parts, leftOut)
        )
        await viewModel.prepare()
        return Scenario(viewModel: viewModel, editor: editor, drafts: drafts, toast: toast, takes: takes, parts: parts, files: files)
    }

    /// The first test of every stage: a take opened on its own.
    @Test func aTakeOpenedOnItsOwnIsAsBefore() async throws {
        let scenario = try await makeScenario(opening: { _, _ in nil })
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        #expect(viewModel.edit.timeline.segments.count == 1)
        #expect(viewModel.edit.partsSeen == nil)
        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.partsOpeningTitle == nil)
        #expect(scenario.editor.cleanUpVideos.isEmpty)
    }

    /// A draft of the first part edited alone (left before the others were recorded): the parts come in on top of it, as an undo
    /// step after its own; its change stays.
    @Test func partsAssembleOnALoneDraft() async throws {
        let drafts = FakeDraftStore()
        let scenario = try await makeScenario(opening: { parts, _ in
            let start = TakeEdit(sourceDuration: 40, aspect: parts[0].aspect)
            var lone = start
            lone.filter = .warm
            var history = EditHistory<EditSnapshot>()
            history.record(EditSnapshot(start))
            try? drafts.save(QuickEditDraft(takeID: parts[0].id, edit: lone, playhead: 0, history: history, savedAt: .now))
            return PartsOpening(takes: parts, seen: [], cutsLongPauses: false)
        }, drafts: drafts)
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        #expect(scenario.order == scenario.parts.map(\.id))
        #expect(viewModel.edit.filter == .warm, "the draft's own change stays")
        #expect(viewModel.edit.partsSeen != nil)
        viewModel.undo()
        #expect(scenario.order == [scenario.parts[0].id], "one Undo takes the parts out")
        #expect(viewModel.edit.filter == .warm)
        #expect(viewModel.edit.partsSeen != nil, "and they're never offered again")
    }

    @Test func thePartsGoInInOrderAsWhereTheEditStarts() async throws {
        let scenario = try await makeScenario(opening: { parts, leftOut in
            PartsOpening(takes: parts, seen: parts.map(\.id) + [leftOut.id], cutsLongPauses: false)
        })
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        #expect(scenario.order == scenario.parts.map(\.id))
        #expect(viewModel.edit.sources.map(\.title) == ["Test script · Take 2", "Test script · Take 3"])
        #expect(!viewModel.canUndo, "Undo never takes the parts apart")
        #expect(viewModel.hasUnsavedChanges, "Done keeps them")
        #expect(Set(viewModel.edit.partsSeen ?? []) == Set(scenario.parts.dropFirst().map(\.id) + [scenario.takes.takes[3].id]))
        #expect(scenario.editor.cleanUpVideos.isEmpty, "nothing cut that wasn't asked")
        #expect(viewModel.done() == true)
        let saved = try #require(scenario.takes.take(id: scenario.parts[0].id)?.edit)
        #expect(saved.timeline.segments.count == 3)
        #expect(Set(saved.partsSeen ?? []) == Set(viewModel.edit.partsSeen ?? []), "Done writes the parts seen")
        #expect(saved.partsSeen?.isEmpty == false)
    }

    /// Left without Done: the draft keeps the parts, and opening it again doesn't put them in twice.
    @Test func aDraftOpensAsItWasLeft() async throws {
        let drafts = FakeDraftStore()
        let opening: ([Take], Take) -> PartsOpening? = { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: false) }
        let first = try await makeScenario(opening: opening, drafts: drafts)
        #expect(first.viewModel.cancel())
        #expect(drafts.drafts[first.parts[0].id]?.edit.timeline.segments.count == 3)
        let reopened = QuickEditViewModel(
            take: first.viewModel.take, takes: first.takes, library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])),
            editing: first.editor, drafts: drafts, toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
            parts: PartsOpening(takes: first.parts, seen: [], cutsLongPauses: false)
        )
        await reopened.prepare()
        defer {
            first.cleanUp()
            EditMediaFiles.remove(reopened.edit.mediaFileNames)
        }
        #expect(reopened.edit.timeline.segments.count == 3)
    }

    /// Opened on a take that isn't the first part: it plays in its own place.
    @Test func theTakeTheEditIsKeptOnPlaysInItsPlace() async throws {
        let scenario = try await makeScenario(opening: { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: false) }, home: 1)
        defer { scenario.cleanUp() }
        #expect(scenario.order == scenario.parts.map(\.id))
    }

    @Test func aPartWhoseFileIsGoneIsSaidAndTheOthersAreIn() async throws {
        let scenario = try await makeScenario(
            opening: { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: false) },
            prepare: { editor, files, _ in editor.missing = [files[0]] }
        )
        defer { scenario.cleanUp() }
        #expect(scenario.order == [scenario.parts[0].id, scenario.parts[2].id])
        #expect(scenario.toast.message?.contains("couldn't be found. The others are in.") == true)
    }

    /// Clean up's pauses (10–12 s and 30–31 s of each recording) cut in all three as one step; Undo takes back the cuts alone.
    @Test func longPausesAreCutInEveryPartAsOneStep() async throws {
        let scenario = try await makeScenario(opening: { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: true) })
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        await Wait.until { scenario.toast.message?.hasSuffix("long pauses cut") == true }
        #expect(scenario.editor.cleanUpVideos.count == 3)
        #expect(scenario.toast.message == "6 long pauses cut")
        #expect(viewModel.edit.timeline.segments.count > 3)
        #expect(viewModel.edit.cutZoom == nil, "no Punch in")
        #expect(viewModel.edit.suggestions.filter { $0.status == .removed }.allSatisfy { $0.cutWhenOpened == true })
        #expect(!VoyageProgress.isPolished(viewModel.edit), "cut by Cue, not by the creator: no Polish")
        #expect(viewModel.document.history.past.count == 1)
        viewModel.undo()
        #expect(scenario.order == scenario.parts.map(\.id))
        #expect(viewModel.edit.editedDuration == 120)
    }

    /// Done while Cut long pauses still runs waits and says that, not "A clip is still being prepared" (18/12/2026, iPhone 18 Pro Max:
    /// the editor was ready in 0.8 s and Done came during the cut); once the cut ends, Done asks if the video is ready to post.
    @Test func doneWaitsForLongPausesAndSaysSo() async throws {
        let (hold, release) = AsyncStream<Void>.makeStream()
        let scenario = try await makeScenario(
            opening: { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: true) },
            prepare: { editor, _, _ in editor.cleanUpHold = hold }
        )
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        await Wait.until { scenario.toast.message == "Cutting long pauses…" }
        viewModel.askIfReadyToPost()
        #expect(viewModel.sheet == nil)
        #expect(scenario.toast.message == "Long pauses are still being cut · Wait a moment")
        #expect(viewModel.pendingWork?.waitMessage == "Long pauses are still being cut · Wait a moment")
        release.finish()
        await Wait.until { scenario.toast.message?.hasSuffix("long pauses cut") == true }
        #expect(viewModel.pendingWork == nil)
        viewModel.askIfReadyToPost()
        #expect(viewModel.sheet == .done)
    }

    // MARK: - A video in parts as the 15 Pro heard it (19/12/2026)

    /// Its first part (10.0 s, the take the edit is kept on), as Clean up heard it: silent until 1.85 s, a pause between two sentences,
    /// and 1.3 s of silence at its end, each cut keeping the detector's padding.
    private static let firstLength: TimeInterval = 10
    private static let firstPauses = [TimeSpan(start: 0.12, end: 1.73), TimeSpan(start: 5.47, end: 6.23), TimeSpan(start: 8.82, end: 9.88)]
    /// Its second part (10.47 s): silent until 0.85 s, a pause, and silence to its end.
    private static let secondLength: TimeInterval = 10.466_666
    private static let secondPauses = [TimeSpan(start: 0.12, end: 0.73), TimeSpan(start: 4.32, end: 5.13), TimeSpan(start: 9.62, end: 10.38)]

    private func measuredScenario(cutsLongPauses: Bool) async throws -> Scenario {
        try await makeScenario(
            opening: { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: cutsLongPauses) }, count: 2,
            prepare: { editor, _, home in
                editor.duration = Self.secondLength
                editor.durations[home] = Self.firstLength
                let padding = SilenceDetector.padding
                editor.pauseDetections[home] = PauseDetection(hearing: .clear, pauses: Self.firstPauses.map { cut in
                    PauseDetection.Pause(cut: cut, silence: TimeSpan(start: cut.start - padding, end: cut.end + padding), isClear: true)
                })
                editor.silences = Self.secondPauses
            }
        )
    }

    /// Each clip as (its part, from, to), to compare with what should play.
    private func expectClips(_ scenario: Scenario, _ expected: [(Int, TimeInterval, TimeInterval)]) {
        let segments = scenario.viewModel.edit.timeline.segments
        #expect(segments.count == expected.count)
        for ((part, start, end), (segment, take)) in zip(expected, zip(segments, scenario.order)) {
            #expect(take == scenario.parts[part].id)
            #expect(abs(segment.sourceStart - start) < 0.001 && abs(segment.sourceEnd - end) < 0.001, "\(segment.sourceStart)–\(segment.sourceEnd)")
        }
        #expect(segments.allSatisfy { $0.duration >= 0.3 }, "no piece shorter than 0.3 s left to play alone")
    }

    /// Cut long pauses left two 0.12 s pieces at the join (the first part's end, the second's start: three cuts in 8 frames) and the
    /// video opening on 1.85 s of silence. Now the join goes straight from one sentence to the next, the video starts a moment before
    /// its first sound, as the start row trims it, and ends half a second after its last: one step, counted in the toast, and one Undo
    /// brings it all back.
    @Test func theMeasuredPartsOpenWithoutPiecesOrASilentStart() async throws {
        let scenario = try await measuredScenario(cutsLongPauses: true)
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        await Wait.until { scenario.toast.message?.hasSuffix("long pauses cut") == true }
        #expect(scenario.toast.message == "6 long pauses cut")
        // The first part's end is a join: its silence goes as a pause, to the part's edge, so the join runs from a breath after its
        // last sound (8.70 s) to a breath before the second part's first (0.85 s). The video's end keeps half a second after its last
        // sound (9.50 s).
        expectClips(scenario, [(0, 1.85 - CleanUpStart.margin, 5.47), (0, 6.23, 8.82), (1, 0.73, 4.32), (1, 5.13, 9.5 + CleanUpEnd.margin)])
        let pauses = viewModel.edit.suggestions.filter { $0.kind == .pause }
        #expect(pauses.count == 6 && pauses.allSatisfy { $0.status == .removed && $0.cutWhenOpened == true })
        #expect(viewModel.document.history.past.count == 1)
        viewModel.undo()
        #expect(scenario.order == scenario.parts.map(\.id))
        #expect(viewModel.edit.timeline.segments.first?.sourceStart == 0)
        #expect(viewModel.edit.timeline.segments.last?.sourceEnd == Self.secondLength)
        #expect(abs(viewModel.edit.editedDuration - (Self.firstLength + Self.secondLength)) < 0.001)
    }

    /// Clean up's Remove on the same parts leaves no piece of their edges either (the silence the video opens on stays the start
    /// row's).
    @Test func theMeasuredPartsRemoveWithoutPieces() async throws {
        let scenario = try await measuredScenario(cutsLongPauses: false)
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        await viewModel.clips.analyzeIfNeeded()
        viewModel.clips.applyCleanUp()
        #expect(scenario.toast.message?.hasPrefix("Removed 5 pauses") == true)
        expectClips(scenario, [(0, 0, 5.47), (0, 6.23, 8.82), (1, 0.73, 4.32), (1, 5.13, 9.62)])
        #expect(viewModel.clips.cleanUpStart != nil)
    }

    @Test func aRoomTooNoisyIsSaidAndNothingIsCut() async throws {
        let scenario = try await makeScenario(
            opening: { parts, _ in PartsOpening(takes: parts, seen: [], cutsLongPauses: true) },
            // The take the edit is kept on: the parts are heard in their copies among the edit's media.
            prepare: { editor, _, home in editor.pauseDetections[home] = PauseDetection(hearing: .tooMuchBackgroundSound, pauses: []) }
        )
        defer { scenario.cleanUp() }
        await Wait.until { scenario.toast.message == "Pauses can't be found reliably here" }
        #expect(!scenario.viewModel.canUndo)
        #expect(scenario.viewModel.edit.editedDuration == 120)
    }
}
