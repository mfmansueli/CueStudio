//
//  TakesFinishedTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Takes' second half, Finished (6.2; owner, 19/12/2026): saved or shared, where, by the day it went out, read from the exports and the
/// confirmed posts as they happen.
@MainActor
@Suite("Takes: Finished")
struct TakesFinishedTests {
    private struct Screen {
        let viewModel: TakesViewModel
        let takes: TakeLibraryService
        let ledger: ExportLedgerService
        let milestones: MilestoneService
        let presentation: PresentationService
        let defaults: TestDefaults
    }

    private func makeScreen(_ recorded: [Take], clock: Date = TestData.now) -> Screen {
        let defaults = TestDefaults()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: recorded))
        takes.load()
        let quota = UsageQuotaService(counter: FakeExportCountStore(), defaults: defaults.defaults)
        let ledger = ExportLedgerService(store: FakeExportLedgerStore(), quota: quota, now: { clock })
        let milestones = MilestoneService(defaults: defaults.defaults)
        let presentation = PresentationService()
        let viewModel = TakesViewModel(
            takes: takes, drafts: FakeDraftStore(), presentation: presentation, toast: ToastService(),
            finishes: TakeFinishService(ledger: ledger, milestones: milestones), now: { clock }
        )
        return Screen(viewModel: viewModel, takes: takes, ledger: ledger, milestones: milestones, presentation: presentation, defaults: defaults)
    }

    private func take(_ title: String, daysAgo: Double, platform: Platform = .tiktok) -> Take {
        var take = TestData.take(scriptID: UUID(), title: title, recordedAt: TestData.now.addingTimeInterval(-daysAgo * 86_400), isBest: true)
        take.platform = platform
        return take
    }

    private func deliver(_ take: Take, _ evidence: DeliveryEvidence, on screen: Screen) {
        let operation = screen.ledger.begin(takeID: take.id, fingerprint: take.id.uuidString, file: URL(filePath: "/tmp/\(take.id).mov"))
        screen.ledger.recordDelivery(evidence, for: operation.id, tier: .subscriber)
        screen.takes.markExported(take.id)
    }

    /// Recorded weeks ago and saved today: Today, "Saved", a step. Confirmed on TikTok: the same card says so at once, and is done.
    @Test func aSavedVideoWaitsToBePostedAndThenSaysWhere() throws {
        let november = take("November", daysAgo: 35), waiting = take("Waiting", daysAgo: 1)
        let screen = makeScreen([november, waiting])
        defer { screen.defaults.tearDown() }
        #expect(screen.viewModel.shelves.count(of: .shared) == 0)
        deliver(november, .photoLibrary(assetID: "a"), on: screen)
        screen.viewModel.shelf = .shared
        #expect(screen.viewModel.blocks.map(\.id) == ["day.today"])
        let saved = try #require(screen.viewModel.blocks.first?.videos.first)
        #expect(saved.isOnlySaved && saved.hasStep)
        #expect(saved.nextStep == "Saved" && saved.stageSentence == "Saved" && saved.rowTagLabels == ["Saved"])
        screen.viewModel.step(saved)
        #expect(screen.presentation.prompter?.reviewAction == .share, "what is left is to post it")

        screen.milestones.recordShare(of: november.id, at: TestData.now, platform: .tiktok)
        let shared = try #require(screen.viewModel.blocks.first?.videos.first)
        #expect(!shared.isOnlySaved && !shared.hasStep)
        #expect(shared.nextStep == "Shared" && shared.stageSentence == "Shared with TikTok")
        #expect(shared.rowTagLabels == ["Shared · TikTok", "Shared"])
    }

    @Test func theTagNamesTwoNetworksAndCountsTheRest() throws {
        let everywhere = take("Everywhere", daysAgo: 0)
        let screen = makeScreen([everywhere])
        defer { screen.defaults.tearDown() }
        deliver(everywhere, .tikTokShareKit, on: screen)
        for platform in [Platform.tiktok, .reels, .shorts] { screen.milestones.recordShare(of: everywhere.id, platform: platform) }
        let video = try #require(screen.viewModel.shelves.shared.first)
        let names = [Platform.tiktok, .reels, .shorts].map(\.label)
        #expect(video.rowTagLabels == ["Shared · \(names[0]) · \(names[1]) · +1", "Shared · \(names[0]) · +2", "Shared"])
    }

    /// The control counts what the halves show, and "Your universe"'s chip opens Finished on the videos it counted.
    @Test func theCountsAreWhatIsShown() {
        let saved = take("Saved", daysAgo: 2), shared = take("Shared", daysAgo: 3), ready = take("Ready", daysAgo: 1)
        let screen = makeScreen([saved, shared, ready])
        defer { screen.defaults.tearDown() }
        deliver(saved, .photoLibrary(assetID: "a"), on: screen)
        deliver(shared, .tikTokShareKit, on: screen)
        screen.milestones.recordShare(of: shared.id, at: TestData.now, platform: .tiktok)
        let viewModel = screen.viewModel
        for shelf in TakeShelf.allCases {
            viewModel.shelf = shelf
            #expect(viewModel.shelves.count(of: shelf) == viewModel.blocks.map(\.total).reduce(0, +))
        }
        #expect(viewModel.shelves.count(of: .shared) == 2 && viewModel.shelves.count(of: .toFinish) == 1)

        viewModel.shelf = .toFinish
        let universe = UniverseVideo.resolve(
            records: screen.milestones.records, takes: screen.takes.takes, scripts: [], fallbackDate: TestData.now
        )
        viewModel.apply(TakesRequest(platform: nil, topic: nil, year: UniverseYears.calendar.component(.year, from: TestData.now)), sharedVideos: universe)
        #expect(viewModel.shelf == .shared)
        #expect(viewModel.blocks.flatMap(\.videos).map(\.title) == ["Shared"], "a video only saved isn't in the universe")
        #expect(viewModel.shelves.count(of: .shared) == universe.count)
    }

    /// What is drawn depends on the layout, and the list knows at once.
    @Test func theGridDrawsOneMoreOfEachMoment() {
        let screen = makeScreen((0..<6).map { take("Ready \($0)", daysAgo: Double($0)) })
        defer { screen.defaults.tearDown() }
        #expect(screen.viewModel.blocks.first?.videos.count == 3)
        screen.viewModel.layout = .grid
        #expect(screen.viewModel.blocks.first?.videos.count == 4)
    }

    @Test func eachEmptyHalfSaysWhy() {
        let reels = take("Reels", daysAgo: 1, platform: .reels)
        let screen = makeScreen([reels])
        defer { screen.defaults.tearDown() }
        let viewModel = screen.viewModel
        viewModel.shelf = .shared
        #expect(viewModel.emptiness == .nothingShared)
        viewModel.filter.platform = .tiktok
        #expect(viewModel.emptiness == .network(.tiktok))
        viewModel.filter.platform = nil
        deliver(reels, .photoLibrary(assetID: "a"), on: screen)
        #expect(viewModel.emptiness == nil)
        viewModel.shelf = .toFinish
        #expect(viewModel.emptiness == .nothingToFinish, "saved is finished")
    }
}
