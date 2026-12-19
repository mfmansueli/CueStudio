//
//  TakeShelvesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Takes in two halves (6.2): To finish by moment, the nearest to being posted first, a few of each then "Show all", Waiting over a month at
/// the end; Finished by the day each went out; the search over both.
@Suite("TakeShelves")
struct TakeShelvesTests {
    private let now = TestData.now
    private let calendar = Calendar(identifier: .gregorian)

    private func video(_ title: String, daysAgo: Double = 0, exported: Bool = false, takes count: Int = 1, draft: Bool = false) -> TakeVideo {
        let script = UUID()
        let takes = (1...count).map { number in
            var take = TestData.take(
                scriptID: script, number: number, recordedAt: now.addingTimeInterval(-daysAgo * 86_400 - Double(number))
            )
            take.scriptTitle = title
            take.isBest = count == 1
            take.isExported = exported
            return take
        }
        return TakeLibraryFilter.videos(from: takes, hasDraft: { _ in draft }).first!
    }

    private func shelves(_ videos: [TakeVideo]) -> TakeShelves {
        TakeShelves(videos: videos, now: now, calendar: calendar)
    }

    @Test func toFinishStartsWithWhatCanBePosted() {
        let shelves = shelves([video("Ready"), video("Editing", draft: true), video("Pick", takes: 2), video("Done", exported: true)])
        #expect(shelves.toFinishBlocks.map(\.title) == [TakeMoment.ready, .editing, .pick].map(\.title))
        #expect(shelves.count(of: .toFinish) == 3)
        #expect(shelves.count(of: .shared) == 1)
        #expect(shelves.sharedBlocks.flatMap(\.videos).map(\.title) == ["Done"])
    }

    @Test(arguments: [(TakeLayout.list, 3), (.grid, 4)])
    func aMomentDrawsAFewAndShowAllOpensEveryOne(layout: TakeLayout, shown: Int) throws {
        let videos = (0..<8).map { video("Ready \($0)", daysAgo: Double($0)) }
        let shelves = TakeShelves(videos: videos, now: now, calendar: calendar, layout: layout)
        let block = try #require(shelves.toFinishBlocks.first)
        #expect(block.videos.count == shown)
        #expect(block.total == 8 && block.hiddenCount == 8 - shown)
        #expect(shelves.place(of: videos[shown - 1].id)?.focus == nil && shelves.place(of: videos[shown].id)?.focus == .moment(.ready))
        #expect(block.focus == .moment(.ready))
        #expect(shelves.blocks(for: .moment(.ready)).first?.videos.count == 8)
    }

    /// Each section goes by what was worked on last: a recording, a star, Done, or an edit left open. Show all goes the same way, and nothing
    /// worked on lately waits over a month.
    @Test func theOneWorkedOnLastIsFirstInItsSection() {
        func touched(_ title: String, daysAgo: Double, _ change: (inout Take) -> Void = { _ in }) -> TakeVideo {
            var take = TestData.take(scriptID: UUID(), number: 1, recordedAt: now.addingTimeInterval(-daysAgo * 86_400), isBest: true)
            take.scriptTitle = title
            change(&take)
            return TakeLibraryFilter.videos(from: [take]).first!
        }
        let recent = (1...7).map { touched("Recorded \($0)", daysAgo: Double($0)) }
        // A star from before `Take.workedOnAt` was kept still counts.
        let starred = touched("Starred", daysAgo: 20) { $0.bestMarkedAt = now.addingTimeInterval(-60) }
        let done = touched("Done", daysAgo: 40) { $0.workedOnAt = now.addingTimeInterval(-120) }
        let shelves = shelves(recent + [starred, done])
        #expect(shelves.toFinishBlocks.first?.videos.map(\.title) == ["Starred", "Done", "Recorded 1"])
        #expect(shelves.blocks(for: .moment(.ready)).first?.videos.map(\.title) == ["Starred", "Done"] + (1...7).map { "Recorded \($0)" })
        #expect(shelves.waiting.isEmpty, "Done lately: not waiting over a month")
        #expect(shelves.place(of: starred.id)?.focus == nil && shelves.place(of: recent[6].id)?.focus == .moment(.ready))
        // An edit left open, saved after everything else.
        let open = recent[6].takes[0].id
        let saved = TakeShelves(videos: recent + [starred], now: now, calendar: calendar) { video in
            video.lastActivity { $0 == open ? now : nil }
        }
        #expect(saved.videos(at: .ready).prefix(2).map(\.title) == ["Recorded 7", "Starred"])
    }

    /// A finished video nothing is known of goes by its newest recording, whatever was worked on since.
    @Test func finishedWithNoDateGoesByItsRecording() {
        var take = video("Older", daysAgo: 1, exported: true).takes[0]
        take.bestMarkedAt = now
        take.workedOnAt = now
        let shelves = shelves([video("Newer", exported: true), TakeLibraryFilter.videos(from: [take]).first!])
        #expect(shelves.sharedBlocks.flatMap(\.videos).map(\.title) == ["Newer", "Older"])
    }

    /// Recorded in November and posted today: under Today, first, with today's date on it.
    @Test func finishedGoesByTheDayItWentOut() throws {
        var old = video("Old", daysAgo: 45, exported: true)
        let record = ShareRecord(takeID: old.takes[0].id, date: now, platforms: [.tiktok], topic: nil)
        old.finish = TakeFinish(takes: old.takes, facts: TakeFinishFacts(operations: [], records: [record]))
        let shelves = shelves([video("Yesterday", daysAgo: 1, exported: true), old])
        #expect(shelves.sharedBlocks.map(\.id) == ["day.today", "day.yesterday"])
        #expect(shelves.shared.map(\.title) == ["Old", "Yesterday"])
        #expect(old.dateLabel == TakeDateLabel.short(now))
    }

    @Test func aVideoUntouchedForAMonthWaitsAtTheEndClosed() throws {
        let shelves = shelves([video("Fresh"), video("Old", daysAgo: 45), video("Old shared", daysAgo: 45, exported: true)])
        let blocks = shelves.toFinishBlocks
        #expect(blocks.map(\.id) == ["moment.ready", "waiting"])
        let waiting = try #require(blocks.last)
        #expect(waiting.videos.isEmpty && waiting.total == 1, "closed: a way in, not cards")
        #expect(shelves.blocks(for: .waiting).first?.videos.map(\.title) == ["Old"])
        #expect(shelves.videos(at: .ready).map(\.title) == ["Fresh"])
    }

    @Test func aVideosPlaceIsItsHalfAndTheScreenThatDrawsIt() {
        let moving = (0..<7).map { video("Ready \($0)", daysAgo: Double($0)) }
        let old = video("Old", daysAgo: 45), done = video("Done", exported: true)
        let shelves = shelves(moving + [old, done])
        let drawn = shelves.place(of: moving[0].id)
        #expect(drawn?.shelf == .toFinish && drawn?.focus == nil, "one of those its moment draws")
        let seventh = shelves.place(of: moving[6].id)
        #expect(seventh?.shelf == .toFinish && seventh?.focus == .moment(.ready), "past them: its moment's own screen")
        let waiting = shelves.place(of: old.id)
        #expect(waiting?.shelf == .toFinish && waiting?.focus == .waiting, "Waiting over a month draws no cards")
        let shared = shelves.place(of: done.id)
        #expect(shared?.shelf == .shared && shared?.focus == nil)
        #expect(shelves.place(of: "gone") == nil)
    }

    @Test func anEditSavedLatelyKeepsAnOldRecordingMoving() {
        let old = video("Old", daysAgo: 45, draft: true)
        let shelves = TakeShelves(videos: [old], now: now, calendar: calendar) { _ in now }
        #expect(shelves.waiting.isEmpty)
        #expect(shelves.toFinishBlocks.map(\.id) == ["moment.editing"])
    }

    @Test func theSearchFindsTitlesInBothHalvesWhateverTheCaseOrAccent() {
        let shelves = shelves([video("Café da manhã"), video("Cafe tour", exported: true), video("Gym")])
        let blocks = shelves.searchBlocks("  CAFE ")
        #expect(blocks.map(\.id) == ["search.toFinish", "search.shared"])
        #expect(blocks.map(\.title) == [TakeShelf.toFinish.title, TakeShelf.shared.title])
        #expect(shelves.searchBlocks("").isEmpty)
        #expect(shelves.searchBlocks("yoga").isEmpty)
    }

    @Test func aMomentFollowsTheVideosStage() {
        #expect(TakeMoment(video("Shared", exported: true)) == nil)
        #expect(TakeMoment(video("Two", takes: 2)) == .pick)
        #expect(TakeMoment(video("Open", draft: true)) == .editing)
    }
}
