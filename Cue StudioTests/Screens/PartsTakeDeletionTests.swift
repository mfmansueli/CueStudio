//
//  PartsTakeDeletionTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The trash in the preview of a part's takes (Before you edit, owner 19/12/2026): when there is none, what comes after a take is thrown away,
/// and what Undo brings back.
@MainActor
@Suite("Before you edit: throwing a take away")
struct PartsTakeDeletionTests {
    private let script = ContinuationData.script()

    /// Part one; part two three times (Take 4 the newest).
    private func tries() -> [Take] {
        [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(4, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
    }

    private struct Scenario {
        let sheet: BeforeYouEditViewModel
        let library: TakeLibraryService
        let drafts: FakeDraftStore
        let toast: ToastService

        /// The part's row (the second), and the take on screen from its ▶︎.
        @MainActor var row: PartsSheetRow { sheet.rows[1] }

        @MainActor func watch(_ number: Int) throws {
            for row in sheet.rows {
                guard let take = row.takes.first(where: { $0.number == number }) else { continue }
                return sheet.watch(take, in: row)
            }
            Issue.record("no Take \(number) in the sheet")
        }

        @MainActor var offersTheTrash: Bool { sheet.preview.map(sheet.canDelete) ?? false }
        @MainActor var numbers: [[Int]] { sheet.rows.map { $0.takes.map(\.number) } }
        @MainActor var playing: [Int] { sheet.opening?.takes.map(\.number) ?? [] }
    }

    private func open(_ takes: [Take]) throws -> Scenario {
        let library = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        library.load()
        let drafts = FakeDraftStore(), toast = ToastService()
        let parts = TakeParts(of: try #require(takes.last), among: takes, script: script, isOn: true)
        let sheet = BeforeYouEditViewModel(
            parts: parts, script: script, takes: library, drafts: drafts, toast: toast, preferences: FakeEditorPreferencesStore()
        )
        return Scenario(sheet: sheet, library: library, drafts: drafts, toast: toast)
    }

    // MARK: - When there is no trash

    @Test func aTryOfOnePartThatHoldsNothingHasTheTrash() throws {
        let scenario = try open(tries())
        for number in 2...4 {
            try scenario.watch(number)
            #expect(scenario.offersTheTrash, "Take \(number)")
        }
    }

    @Test func aPartsOnlyTakeHasNone() throws {
        let scenario = try open(tries())
        try scenario.watch(1)
        #expect(!scenario.offersTheTrash)
        scenario.sheet.deleteWatched()
        #expect(scenario.library.takes.count == 4 && scenario.toast.message == nil)
    }

    /// An edit kept with Done, one left open, and a video already saved or shared are the creator's work.
    @Test func aTakeThatHoldsWorkHasNone() throws {
        var takes = tries()
        takes[1].isEdited = true
        takes[1].edit = TakeEdit(sourceDuration: takes[1].duration, aspect: .portrait)
        takes[2].isExported = true
        let scenario = try open(takes)
        try scenario.drafts.save(QuickEditDraft(
            takeID: takes[3].id, edit: TakeEdit(sourceDuration: takes[3].duration, aspect: .portrait), playhead: 0, history: EditHistory(), savedAt: .now
        ))
        for number in 2...4 {
            try scenario.watch(number)
            #expect(!scenario.offersTheTrash, "Take \(number)")
        }
    }

    /// A take that plays in pieces around a middle recorded again is in two parts.
    @Test func aTakeInPiecesHasNone() throws {
        var whole = ContinuationData.take(1, of: script, until: nil)
        whole.reading?.skipped = [
            TakeReading.Skip(from: ContinuationData.place("Segunda parte", in: script), to: ContinuationData.place("Terceira parte", in: script))
        ]
        let takes = [
            whole, ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Terceira parte", until: nil),
        ]
        let scenario = try open(takes)
        for row in scenario.sheet.rows where row.takes.count > 1 {
            for take in row.takes where take.number == 1 {
                scenario.sheet.watch(take, in: row)
                #expect(!scenario.offersTheTrash)
            }
        }
        #expect(scenario.numbers.filter { $0.contains(1) }.count > 1 || scenario.sheet.rows.contains { $0.saysAnotherPart.contains(whole.id) })
    }

    /// A whole take listed as a try of its longest part says the other part too.
    @Test func aWholeTakeBesideThePartsHasNone() throws {
        let takes = [
            ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: "Segunda parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: nil),
        ]
        let scenario = try open(takes)
        #expect(scenario.numbers.contains { $0.count > 1 && $0.contains(1) }, "\(scenario.numbers)")
        try scenario.watch(1)
        #expect(scenario.sheet.preview?.hasOthers == true && !scenario.offersTheTrash)
        try scenario.watch(3)
        #expect(scenario.sheet.preview?.hasOthers == false || scenario.offersTheTrash)
    }

    // MARK: - After one is thrown away

    /// Another take than the part's: it goes, the next one comes on screen, and the part plays what it played.
    @Test func throwingATryAwayGoesOnToTheNextOne() throws {
        let scenario = try open(tries())
        let screen = scenario.row
        try scenario.watch(3)
        let showing = try #require(scenario.sheet.preview)
        scenario.sheet.deleteWatched()
        #expect(scenario.library.takes.count == 3)
        #expect(scenario.toast.message == PartsWords.takeDeleted && scenario.toast.action != nil)
        let now = try #require(scenario.sheet.preview)
        #expect(now.id == showing.id, "the same screen stays up")
        #expect(now.take.number == 2 && now.row.takes.map(\.number) == [4, 2])
        #expect(scenario.playing == [1, 4] && screen.takes.count == 3)
        // The last one of the list: the first comes next.
        try scenario.watch(2)
        scenario.sheet.deleteWatched()
        #expect(scenario.sheet.preview == nil, "one take left: nothing more to compare")
        #expect(scenario.numbers[1] == [4])
    }

    /// The take in the video: the newest left plays, as the parts' rule gives; Undo makes the deleted one the part's again, on screen.
    @Test func throwingThePartsTakeAwayPutsTheNewestLeftInTheVideoAndUndoBringsItBack() throws {
        let scenario = try open(tries())
        var gone: [Int] = [], next: [Int] = [], back: [Int] = []
        scenario.sheet.onDeleted = { deleted, shown in
            gone.append(deleted.number)
            next.append(shown.number)
        }
        scenario.sheet.onRestored = { back.append($0.number) }
        scenario.sheet.toggleTakes(scenario.row)
        try scenario.watch(4)
        scenario.sheet.deleteWatched()
        #expect(scenario.sheet.preview?.take.number == 3)
        #expect(scenario.playing == [1, 3] && scenario.numbers[1] == [3, 2])
        #expect(scenario.sheet.expanded == scenario.row.id, "the part's list stays open")
        #expect(gone == [4] && next == [3])
        try #require(scenario.toast.action).perform()
        #expect(scenario.sheet.preview?.take.number == 4)
        #expect(scenario.playing == [1, 4] && scenario.numbers[1] == [4, 3, 2])
        #expect(back == [4] && scenario.library.takes.count == 4)
    }

    /// The last but one: the list comes back with the part's other take; Undo brings the deleted one back to it, chosen, and opens nothing.
    @Test func downToOneTheListComesBack() throws {
        let scenario = try open(Array(tries().prefix(3)))
        scenario.sheet.toggleTakes(scenario.row)
        try scenario.watch(3)
        scenario.sheet.deleteWatched()
        #expect(scenario.sheet.preview == nil && scenario.sheet.expanded == nil)
        #expect(scenario.numbers[1] == [2] && scenario.playing == [1, 2])
        try #require(scenario.toast.action).perform()
        #expect(scenario.sheet.preview == nil)
        #expect(scenario.numbers[1] == [3, 2] && scenario.playing == [1, 3])
    }

    /// A take picked (with Use this) keeps playing when another is thrown away, and after a take is deleted Undo doesn't take back a pick
    /// made meanwhile.
    @Test func theCreatorsPickHolds() throws {
        let scenario = try open(tries())
        try scenario.watch(2)
        scenario.sheet.useWatched()
        try scenario.watch(4)
        scenario.sheet.deleteWatched()
        #expect(scenario.playing == [1, 2], "the pick plays")
        try #require(scenario.toast.action).perform()
        #expect(scenario.playing == [1, 2])
        try scenario.watch(2)
        scenario.sheet.deleteWatched()
        #expect(scenario.playing == [1, 4])
        try scenario.watch(3)
        scenario.sheet.useWatched()
        try #require(scenario.toast.action).perform()
        #expect(scenario.playing == [1, 3], "picked after the deletion")
    }

    /// A part left out of the video stays out, and another part keeps its tick.
    @Test func ticksHold() throws {
        let scenario = try open(tries())
        scenario.sheet.toggle(scenario.row)
        try scenario.watch(4)
        scenario.sheet.deleteWatched()
        #expect(!scenario.sheet.isIncluded(scenario.row) && scenario.playing == [1])
        try #require(scenario.toast.action).perform()
        #expect(!scenario.sheet.isIncluded(scenario.row) && scenario.playing == [1])
    }
}
