//
//  TakesPutTogetherTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video recorded in parts, put together as the creator does it (Before you edit as it opens, the editor, then Done, Not yet or Back),
/// as Takes shows it afterwards: the tag, the section, and where a tap goes. What the editor offered (`TakeEdit.partsSeen`) is the
/// editor's own, never set by hand, and the takes are real parts (`TakeParts`).
@MainActor
@Suite("Takes: a video in parts after the editor")
struct TakesPutTogetherTests {
    @MainActor
    private final class Studio {
        let script: Script
        let repository: FakeTakeRepository
        let takes: TakeLibraryService
        let library: ScriptLibraryService
        let drafts = FakeDraftStore()
        let editor = FakeTakeEditor()
        private var files: [URL] = []
        private var media: Set<String> = []

        init(script: Script, takes recorded: [Take]) throws {
            self.script = script
            repository = FakeTakeRepository(takes: recorded)
            takes = TakeLibraryService(repository: repository)
            takes.load()
            library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
            library.load()
            editor.duration = 40
            for take in recorded { try write(take) }
        }

        /// A take recorded since, now in the library.
        func record(_ take: Take) throws {
            try write(take)
            repository.takes.append(take)
            takes.load()
        }

        private func write(_ take: Take) throws {
            let file = takes.videoURL(for: take)
            try Data("video".utf8).write(to: file)
            files.append(file)
        }

        func take(_ id: UUID) throws -> Take { try #require(takes.take(id: id)) }

        /// The video as Takes shows it now, read the way the tab reads it.
        func video(presentation: PresentationService = PresentationService()) throws -> (video: TakeVideo, screen: TakesViewModel) {
            let screen = TakesViewModel(
                takes: takes, drafts: drafts, presentation: presentation, toast: ToastService(), library: library, now: { TestData.now }
            )
            return (try #require(screen.allVideos.first), screen)
        }

        /// Where Edit goes from the review of a take (TakeReviewViewModel.editEntry).
        func entry(from take: Take) -> PartsEditEntry {
            PartsEditEntry.of(
                take, parts: takes.parts(of: take, script: script), draftHoldsParts: { [drafts] in drafts.draft(for: $0)?.edit.partsSeen != nil }
            )
        }

        /// The editor on a take (with Before you edit's opening the first time), ready.
        func open(_ take: Take, opening: PartsOpening? = nil) async throws -> QuickEditViewModel {
            let viewModel = QuickEditViewModel(
                take: try self.take(take.id), takes: takes, library: library, editing: editor, drafts: drafts, toast: ToastService(),
                player: FakeEditPlayback(), mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
                parts: opening
            )
            await viewModel.prepare()
            media.formUnion(viewModel.edit.mediaFileNames.union(viewModel.importedFiles))
            return viewModel
        }

        /// Edit video from a take's review the first time: Before you edit (what is chosen there, else as it opens), its Edit video, the editor.
        func putTogether(from take: Take, choosing: (BeforeYouEditViewModel) -> Void = { _ in }) async throws -> QuickEditViewModel {
            guard case .beforeYouEdit(let parts) = entry(from: take) else {
                Issue.record("Before you edit didn't open")
                throw CancellationError()
            }
            let sheet = BeforeYouEditViewModel(
                parts: parts, script: script, takes: takes, drafts: drafts, toast: ToastService(), preferences: FakeEditorPreferencesStore()
            )
            choosing(sheet)
            let opening = try #require(sheet.opening)
            return try await open(opening.takes[0], opening: opening)
        }

        /// Edit from a take's review once the parts were put together: the editor on the take whose edit or draft has them.
        func reopen(from take: Take) async throws -> QuickEditViewModel {
            guard case .together(let holder) = entry(from: take) else {
                Issue.record("Edit didn't go to the edit that has the parts")
                throw CancellationError()
            }
            return try await open(holder)
        }

        func cleanUp() {
            for file in files { try? FileManager.default.removeItem(at: file) }
            let kept = takes.takes.compactMap(\.edit) + drafts.drafts.values.map(\.edit)
            EditMediaFiles.remove(media.union(kept.flatMap(\.mediaFileNames)))
        }
    }

    private let script = ContinuationData.script()

    private func take(_ number: Int, from start: String? = nil, until stop: String?) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop)
    }

    /// The first three parts of the script, one take each; the last still to record.
    private func threeParts() -> [Take] {
        [take(1, until: "Segunda parte"), take(2, from: "Segunda parte", until: "Terceira parte"), take(3, from: "Terceira parte", until: "Última parte")]
    }

    /// The tag, the section in To finish and what VoiceOver reads.
    private func words(_ video: TakeVideo) -> [String] {
        [video.nextStep, TakeMoment(video)?.title ?? "", video.stageSentence]
    }

    private let putTogether = [String(localized: "Put together"), String(localized: "Put together"), String(localized: "Put together")]
    private let editing = [String(localized: "Edit"), String(localized: "Editing"), TakeStage.edit.sentence]
    private let ready = [String(localized: "Post"), String(localized: "Ready to post"), TakeStage.ready.sentence]

    // MARK: - Done

    /// The first test of every stage: Before you edit, the editor and Done put the parts together; the card says Post, under Ready to post.
    @Test func doneHoldsTheParts() async throws {
        let parts = threeParts()
        let studio = try Studio(script: script, takes: parts)
        defer { studio.cleanUp() }
        #expect(try words(studio.video().video) == putTogether)
        let editor = try await studio.putTogether(from: try studio.take(parts[2].id))
        #expect(editor.edit.timeline.segments.count == 3)
        #expect(editor.done() == true)
        let video = try studio.video().video
        #expect(!video.isApart && video.holder?.id == parts[0].id)
        #expect(words(video) == ready)
    }

    // MARK: - Left before Done (the owner's video, 19/12/2026)

    /// Played together and left with Back or Not yet: the draft has the parts. The card says Edit, under Editing; its tag opens the editor
    /// on the draft as it was left (put together once, the creator's change there); its review still asks for Done before sharing.
    @Test(arguments: [false, true])
    func leavingBeforeDoneKeepsThePartsInTheDraft(notYet: Bool) async throws {
        let parts = threeParts()
        let studio = try Studio(script: script, takes: parts)
        defer { studio.cleanUp() }
        let editor = try await studio.putTogether(from: try studio.take(parts[2].id))
        let home = editor.take.id
        editor.document.changeEdit { $0.filter = .warm }
        if notYet {
            #expect(editor.finish(.notYet) == .notYet)
        } else {
            #expect(editor.cancel())
        }
        let draft = try #require(studio.drafts.draft(for: home))
        #expect(draft.edit.timeline.segments.count == 3 && draft.edit.partsSeen != nil)
        let presentation = PresentationService()
        let (video, screen) = try studio.video(presentation: presentation)
        #expect(video.stage == .edit && video.draftHoldsParts && video.holder == nil)
        #expect(words(video) == editing)
        // The tag: the review of the take the draft is on, straight into its edit.
        screen.step(video)
        #expect(presentation.prompter?.reviewTakeID == home && presentation.prompter?.reviewAction == .edit)
        // The rest of the card: the same review.
        presentation.prompter = nil
        screen.open(video)
        #expect(presentation.prompter?.reviewTakeID == home)
        // Its Edit, from any part: the draft as it was left, never put together again.
        let reopened = try await studio.reopen(from: try studio.take(parts[2].id))
        #expect(reopened.take.id == home && reopened.partsOpeningTitle == nil)
        #expect(reopened.edit.timeline.segments.count == 3, "put together once")
        #expect(reopened.edit.filter == .warm, "the creator's change is there")
        #expect(reopened.done() == true)
        #expect(try words(studio.video().video) == ready)
    }

    /// A part recorded after the draft had them all: the draft no longer has every part, so Put together again; Edit opens the draft and
    /// brings the new part in at its place.
    @Test func aPartRecordedAfterTheDraftIsPutTogetherAgain() async throws {
        let parts = threeParts()
        let studio = try Studio(script: script, takes: Array(parts.prefix(2)))
        defer { studio.cleanUp() }
        let editor = try await studio.putTogether(from: try studio.take(parts[1].id))
        #expect(editor.cancel())
        #expect(try words(studio.video().video) == editing)
        try studio.record(parts[2])
        let video = try studio.video().video
        #expect(video.waitsToBePutTogether && words(video) == putTogether)
        let reopened = try await studio.reopen(from: try studio.take(parts[2].id))
        #expect(reopened.edit.timeline.segments.count == 3, "the new part goes in")
        #expect(reopened.cancel())
        #expect(try words(studio.video().video) == editing)
    }

    /// What the creator's reminder asks on that video (`AppNotificationFacts`): a draft with every part is never "ready to put together";
    /// with none, or a part recorded after it, it is.
    @Test func theDraftHoldsThePartsForAReminderToo() async throws {
        let parts = threeParts()
        let studio = try Studio(script: script, takes: Array(parts.prefix(2)))
        defer { studio.cleanUp() }
        let two = Array(parts.prefix(2))
        #expect(!studio.drafts.holdParts(two.map(\.id), among: two))
        #expect(try await studio.putTogether(from: try studio.take(parts[1].id)).cancel())
        #expect(studio.drafts.holdParts(two.map(\.id), among: two))
        #expect(!studio.drafts.holdParts(parts.map(\.id), among: parts))
    }

    // MARK: - Done, then another take

    /// Put together and Done, then a part recorded again (a newer try at the same words, or Redo this part): it plays that part now, so
    /// the video is apart until the editor offers it. Edit opens the edit, where the try waits (it never goes in by itself); Done there has
    /// the parts together again, so Share no longer sends the creator round from the review to the editor and back.
    @Test(arguments: [false, true])
    func aNewTryOfAPartIsOfferedByTheEditor(redoes: Bool) async throws {
        let parts = threeParts()
        let studio = try Studio(script: script, takes: parts)
        defer { studio.cleanUp() }
        let first = try await studio.putTogether(from: try studio.take(parts[2].id))
        #expect(first.done() == true)
        var again = take(4, from: "Segunda parte", until: "Terceira parte")
        if redoes { again.part?.redoes = parts[1].id }
        try studio.record(again)
        let apart = try studio.video().video
        #expect(apart.parts.map(\.id) == [parts[0].id, again.id, parts[2].id])
        #expect(apart.isApart, "apart until the editor offers it")
        let reopened = try await studio.reopen(from: try studio.take(again.id))
        #expect(reopened.edit.timeline.segments.count == 3, "a new try never goes in by itself")
        #expect(!reopened.edit.sources.contains { $0.takeID == again.id })
        #expect(reopened.done() == true)
        let video = try studio.video().video
        #expect(!video.isApart, "the editor offered it: together again")
        #expect(words(video) == ready)
    }

    /// A part recorded after Done: apart until the editor brings it in at its place; Done has them together again.
    @Test func aPartRecordedAfterDoneIsTogetherAgainAfterDone() async throws {
        let parts = threeParts()
        let studio = try Studio(script: script, takes: Array(parts.prefix(2)))
        defer { studio.cleanUp() }
        #expect(try await studio.putTogether(from: try studio.take(parts[1].id)).done() == true)
        try studio.record(parts[2])
        #expect(try words(studio.video().video) == putTogether)
        let reopened = try await studio.reopen(from: try studio.take(parts[2].id))
        #expect(reopened.edit.timeline.segments.count == 3)
        #expect(reopened.done() == true)
        #expect(try words(studio.video().video) == ready)
    }

    // MARK: - Takes in pieces

    /// A take that went over a stretch (a drag forward) plays in two pieces, with the stretch recorded later between them; Done has them.
    @Test func aTakeInPiecesIsTogetherAfterDone() async throws {
        var first = take(1, until: "Última parte")
        first.reading?.skipped = [
            TakeReading.Skip(from: ContinuationData.place("Segunda parte", in: script), to: ContinuationData.place("Terceira parte", in: script))
        ]
        let recorded = [first, take(2, from: "Última parte", until: nil), take(3, from: "Segunda parte", until: "Terceira parte")]
        let studio = try Studio(script: script, takes: recorded)
        defer { studio.cleanUp() }
        #expect(try studio.video().video.parts.map(\.number) == [1, 3, 1, 2])
        #expect(try await studio.putTogether(from: try studio.take(recorded[2].id)).done() == true)
        let video = try studio.video().video
        #expect(!video.isApart && words(video) == ready)
    }

    /// A whole take redone only in its middle (decision F): the redo plays there, the older take around it; Done has them.
    @Test func aRedoneMiddleIsTogetherAfterDone() async throws {
        let recorded = [take(1, until: "Última parte"), take(2, from: "Segunda parte", until: "Terceira parte")]
        let studio = try Studio(script: script, takes: recorded)
        defer { studio.cleanUp() }
        #expect(try studio.video().video.parts.map(\.number) == [1, 2, 1])
        #expect(try await studio.putTogether(from: try studio.take(recorded[1].id)).done() == true)
        let video = try studio.video().video
        #expect(!video.isApart && words(video) == ready)
    }

    // MARK: - Before you edit's choices

    /// Another try picked for a part (it becomes the part's star), a part left out, and long pauses cut: Done has the parts together.
    @Test func beforeYouEditsChoicesAreTogetherAfterDone() async throws {
        let recorded = [
            take(1, until: "Segunda parte"), take(2, from: "Segunda parte", until: "Terceira parte"),
            take(3, from: "Segunda parte", until: "Terceira parte"), take(4, from: "Terceira parte", until: "Última parte"),
        ]
        let studio = try Studio(script: script, takes: recorded)
        defer { studio.cleanUp() }
        let editor = try await studio.putTogether(from: try studio.take(recorded[3].id)) { sheet in
            guard let second = sheet.rows.first(where: { $0.takes.contains { $0.id == recorded[1].id } }),
                  let last = sheet.rows.first(where: { $0.takes.contains { $0.id == recorded[3].id } }) else { return }
            sheet.choose(recorded[1], in: second)
            sheet.toggle(last)
            sheet.cutsLongPauses = true
        }
        await editor.jobs.finished(.pauses)
        #expect(!editor.edit.sources.contains { $0.takeID == recorded[3].id }, "left out")
        #expect(editor.edit.sources.contains { $0.takeID == recorded[1].id }, "the try picked")
        #expect(editor.done() == true)
        let video = try studio.video().video
        #expect(video.parts.map(\.number) == [1, 2, 4], "the try picked plays its part")
        #expect(!video.isApart && words(video) == ready)
    }

    // MARK: - One part so far

    /// One part, words still to record (QA 18/12/2026, never Post): Edit opens the take on its own, so Done puts nothing together and the
    /// card keeps Put together until the rest is recorded and put together.
    @Test func aLonePartStaysPutTogetherAfterDone() async throws {
        let lone = take(1, until: "Segunda parte")
        let studio = try Studio(script: script, takes: [lone])
        defer { studio.cleanUp() }
        guard case .alone = studio.entry(from: try studio.take(lone.id)) else {
            Issue.record("A lone part opened as parts")
            return
        }
        let editor = try await studio.open(try studio.take(lone.id))
        editor.document.changeEdit { $0.filter = .warm }
        #expect(editor.done() == true)
        let video = try studio.video().video
        #expect(video.isLonePart && video.holder == nil && words(video) == putTogether)
    }
}
