//
//  BestTakeMarkingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The star's toast: where the video went in Takes, and "Delete 2 other takes", which deletes nothing without its tap and whose Undo brings
/// everything back.
@MainActor
@Suite("The star's toast")
struct BestTakeMarkingTests {
    @MainActor
    private final class Studio {
        let repository: FakeTakeRepository
        let takes: TakeLibraryService
        let drafts = FakeDraftStore()
        let toast = ToastService()
        let script: Script?
        private let files: [URL]

        /// `bytes`: the size of each take's recording; 0 leaves the file out.
        init(_ recorded: [Take], script: Script? = nil, bytes: Int = 1_000_000) throws {
            repository = FakeTakeRepository(takes: recorded)
            takes = TakeLibraryService(repository: repository, drafts: drafts)
            takes.load()
            self.script = script
            files = recorded.map { [takes] take in takes.videoURL(for: take) }
            if bytes > 0 { for file in files { try Data(count: bytes).write(to: file) } }
        }

        var marking: BestTakeMarking {
            BestTakeMarking(takes: takes, drafts: drafts, toast: toast, script: { [script] id in id == script?.id ? script : nil })
        }

        func keepDraft(on take: Take) {
            drafts.drafts[take.id] = QuickEditDraft(
                takeID: take.id, edit: TakeEdit(sourceDuration: 30, aspect: .portrait), playhead: 0,
                history: EditHistory<EditSnapshot>(), savedAt: TestData.now
            )
        }

        /// The toast's button, as the hosts tap it.
        func tapTheButton() { toast.perform(toast.action) }

        func cleanUp() { for file in files { try? FileManager.default.removeItem(at: file) } }
    }

    private func versions(_ count: Int = 3) -> [Take] {
        let script = UUID()
        return (1...count).map {
            TestData.take(scriptID: script, number: $0, recordedAt: TestData.now.addingTimeInterval(Double($0) * 60))
        }
    }

    // MARK: - Where it went

    @Test func pickingTheBestSaysTheVideoIsReadyToPost() throws {
        let takes = versions()
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[1].id)
        #expect(studio.takes.take(id: takes[1].id)?.isBest == true)
        #expect(studio.toast.message == "Marked as best · now in Ready to post")
    }

    @Test func withAnEditLeftOpenItGoesToEditing() throws {
        let takes = versions()
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.keepDraft(on: takes[0])
        studio.marking.mark(takes[1].id)
        #expect(studio.toast.message == "Marked as best · now in Editing")
    }

    @Test func withATakeAlreadySavedItGoesToFinished() throws {
        var takes = versions()
        takes[0].isExported = true
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[0].id)
        #expect(studio.toast.message == "Marked as best · now in Finished")
    }

    /// A video that was already out of Pick a take stays where it was: nowhere to send the creator.
    @Test func aStarThatMovesNothingSaysNoPlace() throws {
        let alone = versions(1)
        let studio = try Studio(alone)
        defer { studio.cleanUp() }
        studio.marking.mark(alone[0].id)
        #expect(studio.toast.message == "Marked as best")
        #expect(studio.toast.action == nil)

        let several = versions()
        let other = try Studio(several)
        defer { other.cleanUp() }
        other.marking.mark(several[0].id)
        other.marking.mark(several[2].id)
        #expect(other.toast.message == "Marked as best", "the star went from one take to another")
        #expect(other.takes.takes.filter(\.isBest).map(\.id) == [several[2].id])
    }

    @Test func takingTheStarOffSaysTheVideoIsToPickAgain() throws {
        let takes = versions()
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[1].id)
        studio.toast.dismiss()
        #expect(studio.marking.unmark(takes[1].id))
        #expect(studio.toast.message == "Back in Pick a take")
        #expect(studio.toast.action == nil)

        let alone = versions(1)
        let single = try Studio(alone)
        defer { single.cleanUp() }
        single.marking.mark(alone[0].id)
        single.toast.dismiss()
        #expect(!single.marking.unmark(alone[0].id))
        #expect(single.toast.message == nil, "a single take never goes back to pick")
    }

    // MARK: - The other takes

    @Test func theButtonSaysHowManyAndHowMuchAndDeletesOnlyWhenTapped() throws {
        let takes = versions()
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[1].id)
        let size = Int64(2_000_000).formatted(.byteCount(style: .file).locale(.interface))
        #expect(studio.toast.action?.title == "Delete 2 other takes · \(size)")
        #expect(studio.takes.takes.count == 3, "nothing goes before the tap")
        studio.toast.dismiss()
        #expect(studio.takes.takes.count == 3 && studio.repository.deletedFiles.isEmpty, "nor when the toast goes by itself")

        studio.marking.mark(takes[1].id)
        studio.tapTheButton()
        #expect(studio.takes.takes.map(\.id) == [takes[1].id])
        #expect(studio.toast.message == "2 takes deleted")
        #expect(studio.toast.action?.title == "Undo")
        #expect(studio.repository.deletedFiles.isEmpty, "the files wait for the Undo to go")
        studio.toast.dismiss()
        #expect(Set(studio.repository.deletedFiles) == [takes[0].fileName, takes[2].fileName])
    }

    @Test func oneTakeLeftBehindIsSaidInTheSingular() throws {
        let takes = versions(2)
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[1].id)
        #expect(studio.toast.action?.title.hasPrefix("Delete 1 other take ·") == true)
        studio.tapTheButton()
        #expect(studio.toast.message == "1 take deleted")
    }

    /// Undo: the takes where they were, their recordings, and whatever edit or draft they held.
    @Test func undoBringsBackTheTakesTheirFilesAndTheirEdits() throws {
        let takes = versions()
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[1].id)
        // Captions an export heard meanwhile: no edit of the creator's, and still theirs to get back.
        studio.takes.cacheCaptions([CaptionCue(text: "Okay, real talk.", start: 0, end: 1.5)], transcript: nil, for: takes[0].id)
        let before = studio.takes.takes
        studio.tapTheButton()
        #expect(studio.takes.takes.count == 1)
        studio.tapTheButton()
        #expect(studio.takes.takes == before, "every take as it was, in its place")
        #expect(studio.takes.take(id: takes[0].id)?.edit?.captions.count == 1)
        #expect(studio.repository.deletedFiles.isEmpty)
        #expect(studio.drafts.forgotten.isEmpty)
        for take in takes { #expect(FileManager.default.fileExists(atPath: studio.takes.videoURL(for: take).path)) }
    }

    /// A take that holds an edit, left open or kept, isn't counted nor deleted; with Undo, its draft is still there.
    @Test func takesWithWorkStay() throws {
        var takes = versions(4)
        takes[3].isEdited = true
        takes[3].edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        studio.keepDraft(on: takes[2])
        studio.marking.mark(takes[1].id)
        #expect(studio.toast.action?.title.hasPrefix("Delete 1 other take ·") == true)
        studio.tapTheButton()
        #expect(Set(studio.takes.takes.map(\.id)) == Set(takes.dropFirst().map(\.id)))
        studio.toast.dismiss()
        #expect(studio.drafts.hasDraft(for: takes[2].id))
        #expect(studio.repository.deletedFiles == [takes[0].fileName])
    }

    /// Between the toast and the tap an edit was opened on one of them, or the review has one in use: it stays.
    @Test func whatChangedSinceTheToastStays() throws {
        let takes = versions()
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        var gone: Set<UUID>?
        studio.marking.mark(takes[1].id, onDeleted: { best, others in
            #expect(best.id == takes[1].id)
            gone = others
        })
        studio.keepDraft(on: takes[0])
        studio.tapTheButton()
        #expect(gone == [takes[2].id])
        #expect(studio.toast.message == "1 take deleted")

        let busy = versions()
        let other = try Studio(busy)
        defer { other.cleanUp() }
        other.marking.mark(busy[1].id, isInUse: { _ in true }, onDeleted: { _, _ in Issue.record("nothing was deleted") })
        other.tapTheButton()
        #expect(other.takes.takes.count == 3)
        #expect(other.toast.message == nil)
    }

    /// No size to give back (the recordings are gone, or an edit also plays them): no offer.
    @Test func withNothingToFreeThereIsNoButton() throws {
        let takes = versions()
        let studio = try Studio(takes, bytes: 0)
        defer { studio.cleanUp() }
        studio.marking.mark(takes[1].id)
        #expect(studio.toast.message == "Marked as best · now in Ready to post")
        #expect(studio.toast.action == nil)
    }

    @Test func aRecordingAnEditAlsoPlaysFreesNothing() throws {
        let takes = versions(2)
        let studio = try Studio(takes)
        defer { studio.cleanUp() }
        #expect(studio.takes.recordedBytes(of: takes) == 2_000_000)
        let link = URL.temporaryDirectory.appending(path: "link-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: link) }
        try FileManager.default.linkItem(at: studio.takes.videoURL(for: takes[0]), to: link)
        #expect(studio.takes.recordedBytes(of: takes) == 1_000_000)
    }

    /// The star on a part: no place (parts never move by a star) and no offer.
    @Test func aPartsStarNeitherMovesNorOffers() throws {
        let script = ContinuationData.script()
        let parts = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
        let studio = try Studio(parts, script: script)
        defer { studio.cleanUp() }
        studio.marking.mark(parts[1].id)
        #expect(studio.toast.message == "Marked as best")
        #expect(studio.toast.action == nil)
    }
}
