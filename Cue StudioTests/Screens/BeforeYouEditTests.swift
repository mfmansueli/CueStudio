//
//  BeforeYouEditTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Before you edit: a video's parts as rows in the script's order, what is chosen, what is remembered, and what the editor opens with.
@MainActor
@Suite("Before you edit")
struct BeforeYouEditTests {
    private let script = ContinuationData.script()

    private func take(_ number: Int, from start: String? = nil, until stop: String?) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop)
    }

    /// Part one; part two twice (Take 3 the newer); part three never recorded; the last part.
    private let takes: [Take]

    init() {
        let script = script
        func take(_ number: Int, from start: String? = nil, until stop: String?) -> Take {
            ContinuationData.take(number, of: script, from: start, until: stop)
        }
        takes = [
            take(1, until: "Segunda parte"), take(2, from: "Segunda parte", until: "Terceira parte"),
            take(3, from: "Segunda parte", until: "Terceira parte"), take(4, from: "Última parte", until: nil),
        ]
    }

    private func parts(_ takes: [Take]? = nil) throws -> TakeParts {
        let takes = takes ?? self.takes
        return TakeParts(of: try #require(takes.last), among: takes.reversed(), script: script, isOn: true)
    }

    private func viewModel(
        _ takes: [Take]? = nil, preferences: FakeEditorPreferencesStore = FakeEditorPreferencesStore(), library: TakeLibraryService? = nil
    ) throws -> BeforeYouEditViewModel {
        let takes = takes ?? self.takes
        let library = library ?? {
            let library = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
            library.load()
            return library
        }()
        return BeforeYouEditViewModel(parts: try parts(takes), script: script, takes: library, preferences: preferences)
    }

    private func numbers(_ opening: PartsOpening?) -> [Int] { opening?.takes.map(\.number) ?? [] }

    @Test func thePartsAreRowsInTheScriptsOrderWithWhatIsMissing() throws {
        let rows = PartsSheetPlan.rows(of: try parts(), script: script)
        #expect(rows.map(\.opening) == ["Primeira parte: a ideia.", "Segunda parte: o cenário.", "Terceira parte: a gravação.", "Última parte: a montagem."])
        #expect(rows.map { $0.takes.map(\.number) } == [[1], [3, 2], [], [4]])
        #expect(rows[2].kind == .notRecorded(ContinuationData.place("Terceira parte", in: script)))
        #expect(rows.map(\.startsIncluded) == [true, true, false, true])
    }

    /// A part rewritten since its take shows what the script says there now, and says the script changed.
    @Test func aRewrittenPartShowsTheWordsNowAndSaysSo() throws {
        var rewritten = script
        rewritten.text = rewritten.text.replacingOccurrences(
            of: String(script.text.split(separator: "\n\n")[1]),
            with: "Uma mudança completa. Hoje falo sobre equipamento barato, microfone de lapela e tripé, coisas que qualquer pessoa encontra."
        )
        rewritten.version += 1
        let parts = TakeParts(of: try #require(takes.last), among: takes.reversed(), script: rewritten, isOn: true)
        let rows = PartsSheetPlan.rows(of: parts, script: rewritten)
        let row = try #require(rows.first { $0.takes.contains { $0.number == 3 } })
        #expect(row.isRewritten)
        #expect(row.opening == "Uma mudança completa.")
        #expect(rows.filter(\.isRewritten).count == 1)
    }

    /// Edit from any take: a whole take opens as in 1.0.2; parts never put together open Before you edit; after that, the take holding the
    /// edit (the one open first).
    @Test func editGoesWhereTheVideoIs() throws {
        let whole = take(1, until: nil)
        #expect(PartsEditEntry.of(whole, parts: try parts([whole]), draftHoldsParts: { _ in false }).take?.id == whole.id)
        guard case .beforeYouEdit = PartsEditEntry.of(takes[3], parts: try parts(), draftHoldsParts: { _ in false }) else {
            Issue.record("parts never put together")
            return
        }
        var saved = takes
        var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        edit.partsSeen = []
        saved[0].edit = edit
        #expect(PartsEditEntry.of(saved[3], parts: try parts(saved), draftHoldsParts: { _ in false }).take?.id == saved[0].id)
        let open = takes[2].id
        #expect(PartsEditEntry.of(saved[3], parts: try parts(saved), draftHoldsParts: { $0 == open }).take?.id == open)
    }

    /// Only the first time a video in parts is put together; never for a take alone.
    @Test func itIsNeededOnlyBeforeThePartsWereEverPutTogether() throws {
        #expect(PartsSheetPlan.needsSheet(try parts()))
        var edited = takes
        var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        edit.partsSeen = [edited[1].id]
        edited[0].edit = edit
        #expect(!PartsSheetPlan.needsSheet(try parts(edited)))
        #expect(!PartsSheetPlan.needsSheet(try parts([take(1, until: nil)])))
    }

    @Test func everythingStartsChosenAndEditVideoIsOneTap() throws {
        let sheet = try viewModel()
        #expect(sheet.count == 3)
        #expect(sheet.editTitle == "Edit video · 3 parts")
        let opening = try #require(sheet.opening)
        #expect(numbers(opening) == [1, 3, 4])
        #expect(Set(opening.seen) == Set(takes.map(\.id)))
        #expect(opening.cutsLongPauses)
        #expect(sheet.summary.hasPrefix("3 parts · "))
    }

    /// The take picked becomes its part's star; the star of another part stays.
    @Test func anotherTakeOfAPartIsChosenInPlaceAndBecomesItsPick() throws {
        var starred = takes
        starred[0].isBest = true
        starred[0].bestMarkedAt = ContinuationData.recordedBefore.addingTimeInterval(3600)
        let library = TakeLibraryService(repository: FakeTakeRepository(takes: starred))
        library.load()
        let sheet = try viewModel(starred, library: library)
        let row = sheet.rows[1]
        #expect(sheet.notes(for: row.takes[0], in: row).contains("In your video"))
        sheet.choose(row.takes[1], in: row)
        #expect(numbers(sheet.opening) == [1, 2, 4])
        #expect(library.take(id: takes[1].id)?.isBest == true)
        #expect(library.take(id: takes[0].id)?.isBest == true, "part one keeps its star")
        // Asked again, the part stands with the pick.
        #expect(try viewModel(library.takes, library: library).rows[1].takes.first?.number == 2)
        #expect(sheet.notes(for: row.takes[1], in: row).first == "In your video")
    }

    /// A part unticked stays unticked when the sheet comes back (after Record ›); nothing ticked leaves Edit video off.
    @Test func aPartLeftOutStaysOutAndNothingTickedCantEdit() throws {
        let preferences = FakeEditorPreferencesStore()
        let sheet = try viewModel(preferences: preferences)
        sheet.toggle(sheet.rows[0])
        #expect(numbers(sheet.opening) == [3, 4])
        #expect(sheet.editTitle == "Edit video · 2 parts")
        let again = try viewModel(preferences: preferences)
        #expect(numbers(again.opening) == [3, 4])
        #expect(!again.isIncluded(again.rows[0]))
        again.toggle(again.rows[1])
        #expect(again.editTitle == "Edit video")
        again.toggle(again.rows[3])
        #expect(again.opening == nil && !again.canEdit)
        #expect(again.summary == "Nothing selected")
        // A part not recorded can't be ticked.
        again.toggle(again.rows[2])
        #expect(again.count == 0)
    }

    @Test func cutLongPausesIsRememberedAndOffWhereARoomWasTooNoisy() throws {
        let preferences = FakeEditorPreferencesStore()
        let sheet = try viewModel(preferences: preferences)
        sheet.cutsLongPauses = false
        #expect(!preferences.cutsLongPauses)
        #expect(try viewModel(preferences: preferences).opening?.cutsLongPauses == false)
        var noisy = takes
        var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        edit.pauseHearings = [RecordingPauseHearing(sourceID: nil, hearing: .tooMuchBackgroundSound)]
        noisy[3].edit = edit
        let loud = try viewModel(noisy, preferences: FakeEditorPreferencesStore())
        #expect(loud.pausesUnreliable && !loud.cutsLongPauses)
        #expect(loud.opening?.cutsLongPauses == false)
    }
}
