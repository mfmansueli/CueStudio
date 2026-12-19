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

    private func makeViewModel(_ recorded: [Take]) -> TakesViewModel {
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: recorded))
        takes.load()
        return TakesViewModel(
            takes: takes, drafts: FakeDraftStore(), presentation: PresentationService(), toast: ToastService(), now: { TestData.now }
        )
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

    @Test func aVideoPostedSinceOpensShared() {
        let posted = take("Posted", exported: true)
        let viewModel = makeViewModel([take("Waiting"), posted])
        viewModel.land(TakesLanding(takeID: posted.id))
        #expect(viewModel.shelf == .shared)
        #expect(viewModel.litVideoID == videoID(viewModel, holding: posted))
    }

    @Test func aVideoPastTheSixOpensItsMomentsScreen() {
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

    @Test func theLightGoesAfterAMoment() async {
        let waiting = take("Waiting")
        let viewModel = makeViewModel([waiting])
        viewModel.land(TakesLanding(takeID: waiting.id))
        #expect(viewModel.litVideoID != nil)
        await Wait.until { viewModel.litVideoID == nil }
    }
}
