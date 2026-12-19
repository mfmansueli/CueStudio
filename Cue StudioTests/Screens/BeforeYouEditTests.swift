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
        return BeforeYouEditViewModel(
            parts: try parts(takes), script: script, takes: library, drafts: FakeDraftStore(), toast: ToastService(), preferences: preferences
        )
    }

    private func numbers(_ opening: PartsOpening?) -> [Int] { opening?.takes.map(\.number) ?? [] }

    @Test func thePartsAreRowsInTheScriptsOrderWithWhatIsMissing() throws {
        let rows = PartsSheetPlan.rows(of: try parts(), script: script)
        #expect(rows.map(\.opening) == ["Primeira parte: a ideia.", "Segunda parte: o cenário.", "Terceira parte: a gravação.", "Última parte: a montagem."])
        #expect(rows.map { $0.takes.map(\.number) } == [[1], [3, 2], [], [4]])
        #expect(rows[2].kind == .notRecorded(ContinuationData.place("Terceira parte", in: script)))
        #expect(rows.map(\.startsIncluded) == [true, true, false, true])
    }

    // MARK: - A take in pieces (QA 19/12/2026, video 7)

    /// A whole take whose middle was recorded again: each piece says where it starts and how long it plays, and the video is as long
    /// as Takes says (it said "3 parts · 2:10" for a 0:56 take in two pieces around a 0:17 middle).
    @Test func aRedoneMiddleShowsEachPieceAndItsShare() throws {
        let whole = take(1, until: nil), middle = take(2, from: "Segunda parte", until: "Terceira parte")
        let parts = try parts([whole, middle])
        let sheet = try viewModel([whole, middle])
        #expect(sheet.rows.map(\.opening) == ["Primeira parte: a ideia.", "Segunda parte: o cenário.", "Terceira parte: a gravação."])
        #expect(sheet.rows.map { $0.seconds == nil } == [false, true, false])
        #expect(abs(sheet.length - parts.seconds.reduce(0, +)) < 0.001 && sheet.length < whole.duration + middle.duration)
        let last = try #require(sheet.rows.last)
        #expect(sheet.takeLine(whole, in: last) == PartsWords.take(whole, length: parts.seconds[2]))
    }

    /// A take that jumped over a stretch (a drag forward), the stretch recorded later: the same, and its length is the take's plus the
    /// stretch's, the jump never counted.
    @Test func aSkippedStretchShowsEachPieceAndItsShare() throws {
        var jumped = take(1, until: nil)
        jumped.reading?.skipped = [
            TakeReading.Skip(from: ContinuationData.place("Segunda parte", in: script), to: ContinuationData.place("Terceira parte", in: script))
        ]
        let stretch = take(2, from: "Segunda parte", until: "Terceira parte")
        let sheet = try viewModel([jumped, stretch])
        #expect(sheet.rows.map(\.opening) == ["Primeira parte: a ideia.", "Segunda parte: o cenário.", "Terceira parte: a gravação."])
        #expect(abs(sheet.length - (jumped.duration + stretch.duration)) < 0.001)
    }

    /// Parts one after another play their takes whole, as before.
    @Test func partsOneAfterAnotherShowTheirTakesWhole() throws {
        let sheet = try viewModel()
        #expect(sheet.rows.allSatisfy { $0.seconds == nil })
        #expect(sheet.length == [takes[0], takes[2], takes[3]].reduce(0) { $0 + $1.duration })
        #expect(sheet.takeLine(takes[0], in: sheet.rows[0]) == PartsWords.take(takes[0]))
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

    // MARK: - Watching a part's takes (owner, 19/12/2026)

    /// ▶︎ opens the take asked for; Next (and the swipe) go through the part's takes in the list's order, round and round.
    @Test func watchingGoesRoundThePartsTakesInTheListsOrder() throws {
        let sheet = try viewModel()
        let row = sheet.rows[1]
        #expect(sheet.preview == nil)
        sheet.watch(row.takes[0], in: row)
        let first = try #require(sheet.preview)
        #expect(first.take.number == 3 && first.hasOthers)
        #expect(sheet.previewDetails(first).hasPrefix("1 of 2 · In your video"))
        sheet.watchNeighbor(1)
        let last = try #require(sheet.preview)
        #expect(last.take.number == 2 && last.hasOthers)
        #expect(last.id == first.id, "the same screen stays up")
        #expect(sheet.previewDetails(last) == "2 of 2")
        sheet.watchNeighbor(1)
        #expect(sheet.preview == first, "after the last comes the first again")
        sheet.watchNeighbor(-1)
        #expect(sheet.preview == last, "and before the first, the last")
        // A part with one take has no other to go to.
        let alone = sheet.rows[0]
        sheet.watch(alone.takes[0], in: alone)
        let only = try #require(sheet.preview)
        sheet.watchNeighbor(1)
        #expect(!only.hasOthers && sheet.preview == only)
        // Watching alone chooses nothing, and a take of another part isn't one of this one's.
        sheet.preview = nil
        #expect(numbers(sheet.opening) == [1, 3, 4])
        sheet.watch(takes[0], in: row)
        #expect(sheet.preview == nil)
    }

    /// Use this: the take on screen plays for its part, as a tap on it in the list does (its pick, and the part back in), and the list comes back.
    @Test func useThisChoosesTheTakeOnScreenAndClosesThePreview() throws {
        let library = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        library.load()
        let sheet = try viewModel(library: library)
        let row = sheet.rows[1]
        sheet.toggle(row)
        sheet.watch(row.takes[0], in: row)
        sheet.watchNeighbor(1)
        sheet.useWatched()
        #expect(sheet.preview == nil)
        #expect(numbers(sheet.opening) == [1, 2, 4])
        #expect(sheet.isIncluded(row) && sheet.chosenTake(row)?.number == 2)
        #expect(library.take(id: takes[1].id)?.isBest == true)
        sheet.useWatched()
        #expect(numbers(sheet.opening) == [1, 2, 4], "nothing on screen, nothing chosen")
        // Use this on the one already in the video keeps it.
        sheet.watch(row.takes[1], in: row)
        sheet.useWatched()
        #expect(sheet.preview == nil && numbers(sheet.opening) == [1, 2, 4])
    }

    /// The preview plays what goes in the video: a take that plays whole from its start to its end; a piece, its own stretch of the take,
    /// as long as its line says, and never the middle another take said again.
    @Test func thePreviewPlaysOnlyWhatGoesInTheVideo() throws {
        let sheet = try viewModel()
        for row in sheet.rows {
            for take in row.takes { #expect(sheet.stretch(of: take, in: row) == TimeSpan(start: 0, end: take.duration)) }
        }
        let whole = take(1, until: nil), middle = take(2, from: "Segunda parte", until: "Terceira parte")
        let pieces = try viewModel([whole, middle])
        let spans = pieces.rows.map { pieces.stretch(of: $0.takes[0], in: $0) }
        #expect(spans[0].start == 0 && abs(spans[2].end - whole.duration) < 0.001)
        #expect(spans[2].start > spans[0].end, "the middle isn't in either piece")
        #expect(spans[1] == TimeSpan(start: 0, end: middle.duration))
        for (row, span) in zip(pieces.rows, spans) {
            #expect(abs(span.duration - pieces.length(of: row.takes[0], in: row)) < 0.001)
        }
    }

    // MARK: - Stopped mid-sentence

    private func stopped(_ takes: [Take]) throws -> [Int] {
        let row = try #require(PartsSheetPlan.rows(of: try parts(takes), script: script).first { $0.takes.count > 1 })
        return row.takes.filter { row.stoppedMidSentence.contains($0.id) }.map(\.number)
    }

    /// The four takes, the part's older one (Take 2) stopped before `words`.
    private func stoppingBefore(_ words: String, heard: Bool = true) -> [Take] {
        [takes[0], ContinuationData.take(2, of: script, from: "Segunda parte", until: words, heard: heard), takes[2], takes[3]]
    }

    /// "Tiro da mesa tudo o que | distrai: copo, cabo, papel, chave.": most of the sentence wasn't said.
    @Test func aTakeHeardStoppingInsideASentenceSaysSo() throws {
        #expect(try stopped(stoppingBefore("distrai: copo")) == [2])
        let sheet = try viewModel(stoppingBefore("distrai: copo"))
        let row = sheet.rows[1]
        #expect(sheet.notes(for: row.takes[1], in: row) == ["Stopped mid-sentence"])
        #expect(!sheet.notes(for: row.takes[0], in: row).contains("Stopped mid-sentence"))
    }

    /// Nothing is said that Cue can't tell: a sentence with a word left (often heard too late), a stop between two sentences, a text that
    /// only scrolled.
    @Test func aTakeThatMayHaveSaidItsSentenceSaysNothing() throws {
        #expect(try stopped(stoppingBefore("chave. O fundo")).isEmpty)
        #expect(try stopped(stoppingBefore("O fundo verde")).isEmpty)
        #expect(try stopped(stoppingBefore("distrai: copo", heard: false)).isEmpty)
        #expect(try stopped(takes).isEmpty)
    }

    /// A take that went on into the next part and stopped inside a sentence there has this part whole; the sentence is said again by the next.
    @Test func aStopInTheNextPartIsNotThisParts() throws {
        let past = ContinuationData.take(3, of: script, from: "Segunda parte", until: "bebo água")
        #expect(try stopped([takes[0], takes[1], past, takes[3]]).isEmpty)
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
