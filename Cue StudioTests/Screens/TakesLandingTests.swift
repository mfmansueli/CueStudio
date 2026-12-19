//
//  TakesLandingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A reminder set from Takes, tapped (6.2): Takes opens on the half that holds the video, on its moment's own screen when To finish doesn't draw
/// it, with the video lit for a moment; a take that is gone opens To finish, nothing lit.
@MainActor
@Suite("TakesViewModel · landing")
struct TakesLandingTests {
    private func take(_ title: String, hoursAgo: Double = 1, exported: Bool = false, platform: Platform = .tiktok) -> Take {
        var take = TestData.take(scriptID: UUID(), title: title, recordedAt: TestData.now.addingTimeInterval(-hoursAgo * 3600), isBest: true)
        take.isExported = exported
        take.platform = platform
        return take
    }

    private func makeViewModel(_ recorded: [Take]) -> TakesViewModel { makeScreen(recorded, now: TestData.now).viewModel }

    private func makeScreen(_ recorded: [Take], now: Date) -> (viewModel: TakesViewModel, takes: TakeLibraryService) {
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: recorded))
        takes.load()
        let viewModel = TakesViewModel(
            takes: takes, drafts: FakeDraftStore(), presentation: PresentationService(), toast: ToastService(), now: { now }
        )
        return (viewModel, takes)
    }

    private func videoID(_ viewModel: TakesViewModel, holding take: Take) -> String? {
        viewModel.allVideos.first { video in video.takes.contains { $0.id == take.id } }?.id
    }

    @Test func aReminderOpensToFinishOnItsVideoLit() throws {
        let waiting = take("Waiting"), posted = take("Posted", exported: true)
        let viewModel = makeViewModel([waiting, posted])
        viewModel.shelf = .shared
        viewModel.query = "Posted"
        viewModel.land(TakesLanding(takeID: waiting.id))
        #expect(viewModel.shelf == .toFinish)
        #expect(viewModel.query.isEmpty, "the search goes: its results would replace the halves")
        #expect(viewModel.focus == nil)
        let id = try #require(videoID(viewModel, holding: waiting))
        #expect(viewModel.litVideoID == id)
        #expect(viewModel.blocks.flatMap(\.videos).contains { $0.id == id }, "drawn where it is lit")
    }

    @Test func aVideoPostedSinceOpensFinished() {
        let posted = take("Posted", exported: true)
        let viewModel = makeViewModel([take("Waiting"), posted])
        viewModel.land(TakesLanding(takeID: posted.id))
        #expect(viewModel.shelf == .shared)
        #expect(viewModel.litVideoID == videoID(viewModel, holding: posted))
    }

    @Test func aVideoItsMomentDoesntDrawOpensTheMomentsScreen() {
        let recorded = (0..<7).map { take("Ready \($0)", hoursAgo: Double($0 + 1)) }
        let viewModel = makeViewModel(recorded)
        viewModel.land(TakesLanding(takeID: recorded[6].id))
        #expect(viewModel.shelf == .toFinish)
        #expect(viewModel.focus == .moment(.ready))
        #expect(viewModel.blocks(for: .moment(.ready)).flatMap(\.videos).contains { $0.id == viewModel.litVideoID })
    }

    @Test func aChipThatHidesTheVideoGoesAndOneThatDoesntStays() {
        let tiktok = take("TikTok"), reels = take("Reels", platform: .reels)
        let viewModel = makeViewModel([tiktok, reels])
        viewModel.filter.platform = .reels
        viewModel.land(TakesLanding(takeID: tiktok.id))
        #expect(viewModel.filter.platform == nil, "the Reels chip hid the TikTok video")
        viewModel.filter.platform = .reels
        viewModel.land(TakesLanding(takeID: reels.id))
        #expect(viewModel.filter.platform == .reels, "the chip showing it stays")
        #expect(viewModel.litVideoID == videoID(viewModel, holding: reels))
    }

    @Test func aTakeNoLongerHereOpensToFinishWithNothingLit() {
        let posted = take("Posted", exported: true)
        let viewModel = makeViewModel([take("Waiting"), posted])
        viewModel.land(TakesLanding(takeID: posted.id))
        viewModel.land(TakesLanding(takeID: UUID()))
        #expect(viewModel.shelf == .toFinish)
        #expect(viewModel.litVideoID == nil)
        viewModel.shelf = .shared
        viewModel.land(TakesLanding(takeID: nil))
        #expect(viewModel.shelf == .toFinish && viewModel.focus == nil)
    }

    // MARK: - After the star

    /// The star notes the moment it is given (the clock's), so these videos were recorded before the test runs.
    private static let today = Date.now

    /// Two takes of a script, none starred: a video to pick.
    private func toPick(_ title: String, hoursAgo: Double = 1) -> [Take] {
        let script = UUID()
        return (1...2).map {
            TestData.take(scriptID: script, title: title, number: $0, recordedAt: Self.today.addingTimeInterval(-hoursAgo * 3600 + Double($0)))
        }
    }

    /// The video just starred leaves Pick a take: the list goes to it, first in its new section, however old it is.
    @Test func theStarBringsTheListToTheVideosNewPlace() throws {
        let starred = toPick("Starred", hoursAgo: 24 * 40)
        let waiting = (0..<7).map { index in
            var ready = take("Ready \(index)")
            ready.recordedAt = Self.today.addingTimeInterval(-Double(index + 1) * 3600)
            return ready
        }
        let (viewModel, takes) = makeScreen(starred + waiting, now: Self.today)
        viewModel.shelf = .shared
        takes.setBest(starred[0].id, isBest: true)
        viewModel.land(TakesLanding(takeID: starred[0].id, isAfterStar: true))
        #expect(viewModel.shelf == .toFinish && viewModel.focus == nil)
        let id = try #require(videoID(viewModel, holding: starred[0]))
        #expect(viewModel.litVideoID == id)
        let section = try #require(viewModel.blocks.first { $0.videos.contains { $0.id == id } })
        #expect(section.videos.first?.id == id)
        #expect(section.videos.first?.stage == .ready)
    }

    /// The creator's search, chip and moment's screen stay as they left them: a video no longer there isn't chased.
    @Test func afterTheStarTheScreenStaysAsItWasLeft() {
        let first = toPick("First"), second = toPick("Second", hoursAgo: 2)
        let (viewModel, takes) = makeScreen(first + second, now: Self.today)
        viewModel.focus = .moment(.pick)
        takes.setBest(first[0].id, isBest: true)
        viewModel.land(TakesLanding(takeID: first[0].id, isAfterStar: true))
        #expect(viewModel.focus == .moment(.pick), "the next one to pick is there")
        #expect(viewModel.litVideoID == nil)

        viewModel.focus = nil
        viewModel.query = "Second"
        takes.setBest(second[0].id, isBest: true)
        viewModel.land(TakesLanding(takeID: second[0].id, isAfterStar: true))
        #expect(viewModel.query == "Second")
        #expect(viewModel.litVideoID != nil && viewModel.litVideoID == videoID(viewModel, holding: second[0]), "lit among the results")

        viewModel.query = ""
        viewModel.filter.platform = .reels
        viewModel.land(TakesLanding(takeID: second[0].id, isAfterStar: true))
        #expect(viewModel.filter.platform == .reels)
        #expect(viewModel.litVideoID == nil, "the chip hides it")
    }

    /// Mark as best in the video's own menu, on Takes: said and lit at once.
    @Test func theMenusStarLightsItsVideo() throws {
        var alone = take("Alone")
        alone.isBest = false
        let viewModel = makeViewModel([alone, take("Other", hoursAgo: 2)])
        let video = try #require(viewModel.allVideos.first { $0.takes.contains { $0.id == alone.id } })
        viewModel.markBest(video)
        #expect(viewModel.allVideos.first { $0.id == video.id }?.best?.isBest == true)
        #expect(viewModel.litVideoID == video.id)
    }

    @Test func theLightGoesAfterAMoment() async {
        let waiting = take("Waiting")
        let viewModel = makeViewModel([waiting])
        viewModel.land(TakesLanding(takeID: waiting.id))
        #expect(viewModel.litVideoID != nil)
        await Wait.until { viewModel.litVideoID == nil }
    }
}
