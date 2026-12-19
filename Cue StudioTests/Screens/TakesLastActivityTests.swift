//
//  TakesLastActivityTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What counts as working on a video in Takes (owner, 19/12/2026): a star or Done on an old recording brings it to the top of its section,
/// never into "Waiting over a month", through the same service the buttons use.
@MainActor
@Suite("Takes: what was worked on last")
struct TakesLastActivityTests {
    private func take(_ title: String, daysAgo: Double, script: UUID = UUID(), number: Int = 1, best: Bool = true) -> Take {
        TestData.take(scriptID: script, title: title, number: number, recordedAt: Date.now.addingTimeInterval(-daysAgo * 86_400), isBest: best)
    }

    private func screen(_ takes: TakeLibraryService, drafts: FakeDraftStore = FakeDraftStore()) -> TakesViewModel {
        TakesViewModel(takes: takes, drafts: drafts, presentation: PresentationService(), toast: ToastService())
    }

    private func library(_ recorded: [Take]) -> TakeLibraryService {
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: recorded))
        takes.load()
        return takes
    }

    /// Every section To finish draws: its id, then its videos.
    private func sections(_ screen: TakesViewModel) -> [String] {
        screen.blocks.map { block in ([block.id] + block.videos.map(\.title)).joined(separator: " ") }
    }

    @Test func aStarOnAnOldVideoBringsItToTheTop() {
        let script = UUID()
        let old = [take("Old", daysAgo: 45, script: script, best: false), take("Old", daysAgo: 44, script: script, number: 2, best: false)]
        let takes = library(old + [take("Today", daysAgo: 0.1)])
        let screen = screen(takes)
        #expect(sections(screen) == ["moment.ready Today", "waiting"])
        takes.setBest(old[0].id, isBest: true)
        #expect(sections(screen) == ["moment.ready Old Today"])
    }

    /// Taking the star off is working on it too: back in Pick a take, at the top, never in the closed row.
    @Test func aStarTakenOffAnOldVideoKeepsItOutOfTheWaiting() {
        let script = UUID()
        var old = [take("Old", daysAgo: 45, script: script), take("Old", daysAgo: 44, script: script, number: 2, best: false)]
        old[0].bestMarkedAt = old[1].recordedAt.addingTimeInterval(60)
        let takes = library(old + [take("Today", daysAgo: 0.1)])
        let screen = screen(takes)
        #expect(sections(screen) == ["moment.ready Today", "waiting"])
        takes.setBest(old[0].id, isBest: false)
        #expect(sections(screen) == ["moment.pick Old", "moment.ready Today"])
    }

    /// The date only says where the video sits: a library from before it was kept opens without it, and it goes to disk and back.
    @Test func theDateIsOptionalAndKept() throws {
        var starred = take("Old", daysAgo: 45)
        let before = try JSONEncoder().encode(starred)
        #expect(String(bytes: before, encoding: .utf8)?.contains("workedOnAt") == false, "nothing written until it happens")
        #expect(try JSONDecoder().decode(Take.self, from: before).workedOnAt == nil)
        starred.workedOnAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        #expect(try JSONDecoder().decode(Take.self, from: try JSONEncoder().encode(starred)).workedOnAt == starred.workedOnAt)
    }

    @Test func doneOnAnOldVideoBringsItToTheTop() throws {
        let old = take("Old", daysAgo: 45)
        let takes = library([old, take("Today", daysAgo: 0.1)])
        let drafts = FakeDraftStore()
        let edit = TakeEdit(sourceDuration: old.duration, aspect: old.aspect)
        try drafts.save(QuickEditDraft(takeID: old.id, edit: edit, playhead: 0, history: EditHistory(), savedAt: .now))
        let screen = screen(takes, drafts: drafts)
        #expect(sections(screen) == ["moment.editing Old", "moment.ready Today"])
        // Done: the edit is the take's, the draft goes.
        try takes.applyEdit(edit, to: old.id)
        drafts.discard(takeID: old.id)
        screen.refresh()
        #expect(sections(screen) == ["moment.ready Old Today"])
    }
}
