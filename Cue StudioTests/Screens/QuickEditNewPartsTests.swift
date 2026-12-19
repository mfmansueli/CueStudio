//
//  QuickEditNewPartsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video whose parts were put together, opened again after another part was recorded: it goes in at its place, as one undo step
/// (with its captions, when the video has some); a part the creator took out, or undid, never comes back.
@MainActor
@Suite("Quick edit: a part recorded later")
struct QuickEditNewPartsTests {
    @MainActor
    private struct Reopened {
        let viewModel: QuickEditViewModel
        let editor: FakeTakeEditor
        let files: [URL]
        /// Opens the editor on Take 1 again, as the review does once the parts are together.
        let open: () async throws -> QuickEditViewModel

        func cleanUp() {
            for file in files { try? FileManager.default.removeItem(at: file) }
            EditMediaFiles.remove(viewModel.edit.mediaFileNames)
        }
    }

    private let script: Script
    /// The four parts of the script, one take each.
    private let parts: [Take]

    init() {
        let script = ContinuationData.script()
        self.script = script
        parts = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Terceira parte", until: "Última parte"),
            ContinuationData.take(4, of: script, from: "Última parte", until: nil),
        ]
    }

    /// `first` takes (all but one) opened, as Before you edit puts them together when `together`, changed by `beforeDone` and saved on
    /// the first; then `later` is in the library and the editor opens again.
    private func reopened(
        first: [Take], later: Take, together: Bool = true, pieces: [Range<Int>?] = [],
        beforeDone: (QuickEditViewModel) async -> Void = { _ in }
    ) async throws -> Reopened {
        // A take in pieces is in the opening once a piece, in the library once.
        let recorded = first.enumerated().filter { index, take in !first.prefix(index).contains { $0.id == take.id } }.map(\.element)
        let repository = FakeTakeRepository(takes: recorded)
        let takes = TakeLibraryService(repository: repository)
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let files = (recorded + [later]).map { takes.videoURL(for: $0) }
        for file in files { try Data("video".utf8).write(to: file) }
        let home = first[0].id
        func open(_ opening: PartsOpening?) async throws -> QuickEditViewModel {
            let viewModel = QuickEditViewModel(
                take: try #require(takes.take(id: home)), takes: takes, library: library, editing: editor,
                drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
                mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(), parts: opening
            )
            await viewModel.prepare()
            return viewModel
        }
        let opened = try await open(together ? PartsOpening(takes: first, seen: [], cutsLongPauses: false, pieces: pieces) : nil)
        await beforeDone(opened)
        #expect(opened.done() == true)
        repository.takes.append(later)
        takes.load()
        return Reopened(viewModel: try await open(nil), editor: editor, files: files, open: { try await open(nil) })
    }

    private func reopened(tookOutPartTwo: Bool = false) async throws -> Reopened {
        try await reopened(first: [parts[0], parts[1], parts[3]], later: parts[2]) { viewModel in
            if tookOutPartTwo, let second = viewModel.edit.timeline.segments.dropFirst().first { viewModel.clips.deleteClip(second.id) }
        }
    }

    private func order(_ viewModel: QuickEditViewModel) -> [Int] {
        viewModel.edit.timeline.segments.compactMap { segment in
            let id = segment.sourceID.map { source in viewModel.edit.sources.first { $0.id == source }?.takeID } ?? viewModel.take.id
            return parts.firstIndex { $0.id == id }.map { $0 + 1 }
        }
    }

    /// The first test of every stage: whole takes of a script, never put together as parts, open as in 1.0.2.
    @Test func aWholeTakeReopensAsBefore() async throws {
        let whole = [ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: nil)]
        let opened = try await reopened(first: [whole[0]], later: whole[1], together: false)
        defer { opened.cleanUp() }
        #expect(opened.viewModel.edit.timeline.segments.count == 1)
        #expect(opened.viewModel.edit.partsSeen == nil)
        #expect(opened.viewModel.toast.message == nil)
        #expect(!opened.viewModel.canUndo)
    }

    @Test func aPartRecordedLaterGoesInAtItsPlaceAsOneStep() async throws {
        let opened = try await reopened()
        defer { opened.cleanUp() }
        #expect(order(opened.viewModel) == [1, 2, 3, 4])
        #expect(opened.viewModel.toast.message == "New part added, in the script's order")
        #expect(opened.viewModel.canUndo)
        opened.viewModel.undo()
        #expect(order(opened.viewModel) == [1, 2, 4])
        #expect(!opened.viewModel.canUndo, "one step")
    }

    @Test func aPartTakenOutNeverComesBack() async throws {
        let opened = try await reopened(tookOutPartTwo: true)
        defer { opened.cleanUp() }
        #expect(order(opened.viewModel) == [1, 3, 4])
    }

    /// Undone, the new part stays out: saved and opened again, it isn't offered a second time.
    @Test func aPartUndoneStaysOut() async throws {
        let opened = try await reopened()
        defer { opened.cleanUp() }
        opened.viewModel.undo()
        #expect(opened.viewModel.done() == true)
        let again = try await opened.open()
        #expect(order(again) == [1, 2, 4])
        #expect(again.toast.message != "New part added, in the script's order")
        #expect(!again.canUndo)
    }

    /// A video with captions: only the new part is heard, its lines join the others, and the one Undo takes back the part and its lines.
    @Test func aLaterPartIsCaptionedWhenTheVideoHasCaptions() async throws {
        var heardBefore = 0
        var linesBefore: [CaptionCue] = []
        let opened = try await reopened(first: [parts[0], parts[1], parts[3]], later: parts[2]) { viewModel in
            viewModel.captions.makeCaptions()
            await viewModel.jobs.finished(.captions)
            heardBefore = viewModel.edit.captions.count
            linesBefore = viewModel.edit.captions
        }
        defer { opened.cleanUp() }
        let viewModel = opened.viewModel
        await viewModel.jobs.finished(.captions)
        #expect(heardBefore > 0)
        let newSource = try #require(viewModel.edit.sources.first { $0.takeID == parts[2].id })
        #expect(opened.editor.captionVideos.last == EditMediaFiles.url(for: newSource.fileName))
        #expect(opened.editor.captionVideos.count == 4, "the three recordings once, then only the new one")
        let newLines = viewModel.edit.captions.filter { $0.sourceID == newSource.id }
        #expect(!newLines.isEmpty)
        let kept = viewModel.edit.captions.filter { $0.sourceID != newSource.id }
        #expect(kept.count == linesBefore.count && Set(kept) == Set(linesBefore), "the lines already there stay as they were")
        #expect(viewModel.edit.sourceTranscripts.contains { $0.sourceID == newSource.id })
        viewModel.undo()
        #expect(order(viewModel) == [1, 2, 4])
        #expect(viewModel.edit.captions == linesBefore)
        #expect(!viewModel.canUndo, "the part and its lines are one step")
    }

    // MARK: - Between two pieces of a take

    /// Take 1 went over the second part (a drag forward) and read on to the last; take 4 read the last part. Then the second is recorded.
    private var jumped: [Take] {
        var first = ContinuationData.take(1, of: script, until: "Última parte")
        first.reading?.skipped = [
            TakeReading.Skip(from: ContinuationData.place("Segunda parte", in: script), to: ContinuationData.place("Terceira parte", in: script))
        ]
        return [
            first, ContinuationData.take(4, of: script, from: "Última parte", until: nil),
            ContinuationData.take(5, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
    }

    /// What plays, in order: each clip's take, and the seconds of it.
    private func plays(_ viewModel: QuickEditViewModel) -> [(take: UUID?, span: TimeSpan)] {
        viewModel.edit.timeline.segments.map { segment in
            let take = segment.sourceID.map { id in viewModel.edit.sources.first { $0.id == id }?.takeID } ?? viewModel.take.id
            return (take, segment.span)
        }
    }

    /// Where take 1's pieces meet when its words can't be heard: its recording's length (the fake editor's 30 s) shared by their words.
    /// The stretch it jumped over (a drag forward) takes no share: only the words of its two pieces count.
    private func meeting(of takes: [Take]) throws -> (TimeInterval, [Range<Int>]) {
        let video = try #require(TakeParts(video: takes, script: script))
        let pieces = video.parts.filter { $0.take.id == takes[0].id }.compactMap(\.spoken)
        #expect(pieces.count == 2)
        guard pieces.count == 2 else { throw CancellationError() }
        return (30 * Double(pieces[0].count) / Double(pieces[0].count + pieces[1].count), pieces)
    }

    /// Put together with take 1 whole, its second part recorded later goes in between its pieces: take 1 is cut where they meet, in the
    /// same undo step, and nothing of it plays twice.
    @Test func aPartBetweenTwoPiecesCutsTheTakeThere() async throws {
        let takes = jumped
        let (meeting, _) = try meeting(of: takes)
        let opened = try await reopened(first: Array(takes.prefix(2)), later: takes[2])
        defer { opened.cleanUp() }
        let played = plays(opened.viewModel)
        #expect(played.map(\.take) == [takes[0].id, takes[2].id, takes[0].id, takes[1].id])
        #expect(abs(played[0].span.start) < 0.000_1 && abs(played[0].span.end - meeting) < 0.001)
        #expect(abs(played[2].span.start - meeting) < 0.001 && abs(played[2].span.end - 30) < 0.001)
        #expect(opened.viewModel.toast.message == "New part added, in the script's order")
        opened.viewModel.undo()
        #expect(plays(opened.viewModel).map(\.take) == [takes[0].id, takes[1].id], "the cut and the part are one step")
        #expect(!opened.viewModel.canUndo)
    }

    /// Put together already in pieces (as Before you edit opens a take in pieces), the part goes between them.
    @Test func aPartGoesBetweenPiecesAlreadyApart() async throws {
        let takes = jumped
        let (meeting, pieces) = try meeting(of: takes)
        let opened = try await reopened(
            first: [takes[0], takes[0], takes[1]], later: takes[2], pieces: [pieces[0], pieces[1], nil]
        )
        defer { opened.cleanUp() }
        let played = plays(opened.viewModel)
        #expect(played.map(\.take) == [takes[0].id, takes[2].id, takes[0].id, takes[1].id])
        #expect(abs(played[0].span.end - meeting) < 0.001 && abs(played[2].span.start - meeting) < 0.001)
    }
}
