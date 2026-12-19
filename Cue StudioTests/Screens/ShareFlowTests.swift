//
//  ShareFlowTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// "Share to universe" (8.1), from the networks to the last "Posted on {network}?": one export for all of them, what counts and when, and only a yes
/// lights a planet.
@MainActor
@Suite("ShareFlow")
struct ShareFlowTests {
    private struct Scenario {
        let flow: ShareFlow
        let review: TakeReviewViewModel
        let sharing: FakeVideoSharing
        let exporter: FakeVideoExporter
        let photos: FakePhotoSaver
        let ledger: ExportLedgerService
        let quota: UsageQuotaService
        let queues: ShareQueueService
        let milestones: MilestoneService
        let toast: ToastService
        let take: Take
        let defaults: TestDefaults
        var finished: Finished
    }

    /// What `onFinished` heard.
    @MainActor
    final class Finished {
        var networks: [ShareDestination]?
    }

    private func makeScenario(
        usedExports: Int = 0, platform: Platform? = .tiktok, tier: @escaping @MainActor () -> MembershipTier = { .free }
    ) -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: "Okay, real talk.")
        var take = TestData.take(scriptID: script.id)
        take.platform = platform
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let quota = UsageQuotaService(counter: FakeExportCountStore(count: usedExports), defaults: defaults.defaults)
        let exporter = FakeVideoExporter()
        let photos = FakePhotoSaver()
        let ledger = ExportLedgerService(store: FakeExportLedgerStore(), quota: quota)
        let toast = ToastService()
        // As shipped: every network by the share sheet unless a test gives it its own route.
        let sharing = FakeVideoSharing()
        sharing.defaultRoute = .activitySheet
        let review = TakeReviewViewModel(
            takeID: take.id, takes: takes, quota: quota, tier: tier,
            exporter: exporter, photos: photos, sharing: sharing, ledger: ledger, editing: FakeTakeEditor(), library: library,
            rules: TestData.rulesService(), profile: CreatorProfileService(defaults: defaults.defaults),
            preferences: PreferencesService(defaults: defaults.defaults), drafts: FakeDraftStore(), toast: toast
        )
        let queues = ShareQueueService(defaults: defaults.defaults)
        let milestones = MilestoneService(defaults: defaults.defaults)
        let flow = ShareFlow(
            review: review, queues: queues, milestones: milestones, library: library, defaults: defaults.defaults, toast: toast
        )
        flow.settle = .zero
        flow.copies = { _ in }
        let finished = Finished()
        flow.onFinished = { _, networks in finished.networks = networks }
        return Scenario(
            flow: flow, review: review, sharing: sharing, exporter: exporter, photos: photos, ledger: ledger, quota: quota, queues: queues,
            milestones: milestones, toast: toast, take: take, defaults: defaults, finished: finished
        )
    }

    /// The Ready screen's video: rendered, nothing delivered.
    private func rendered(_ scenario: Scenario) async -> ExportedVideo? {
        await scenario.review.render()
        guard case .readyToTravel(let video)? = scenario.review.celebration else { return nil }
        return video
    }

    // MARK: - Making the file

    @Test func renderingTheFileCountsNothingAndNeedsNoFreeExports() async throws {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        _ = try #require(await rendered(scenario))
        #expect(scenario.exporter.exports.count == 1)
        #expect(scenario.quota.exportsUsed == 5)
        #expect(!scenario.review.showsExportReady, "making the file is free; delivering it is not")
    }

    @Test func theNetworkTheScriptIsForIsTickedAndTheOthersAreNot() async throws {
        let scenario = makeScenario(platform: .reels)
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        #expect(scenario.flow.picked == [.reels] && scenario.flow.step == .picker)
        scenario.flow.toggle(.linkedin)
        scenario.flow.toggle(.reels)
        #expect(scenario.flow.picked == [.linkedin], "the order is the order they were picked")
    }

    @Test func theButtonSaysWhatItDoes() async throws {
        let scenario = makeScenario(platform: nil)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.flow.startTitle == "Pick a network" && !scenario.flow.canStart)
        scenario.flow.toggle(.tiktok)
        #expect(scenario.flow.startTitle == "Share to TikTok")
        scenario.flow.toggle(.reels)
        scenario.flow.toggle(.linkedin)
        #expect(scenario.flow.startTitle == "Share to 3 networks")
    }

    @Test func theCostLineSaysWhatIsLeft() async throws {
        let scenario = makeScenario(usedExports: 1)
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        #expect(scenario.flow.costLine?.text == "Uses 1 free export · 1 left after this")
    }

    // MARK: - Other apps

    /// The last row of the networks (the share icon until 17/12/2026): the networks close, and the system share sheet comes up with the same file,
    /// nothing exported again and nothing unpicked.
    @Test func otherAppsClosesTheNetworksAndOpensTheShareSheetWithTheSameFile() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let video = try #require(await rendered(scenario))
        scenario.flow.openPicker(with: video)
        await scenario.flow.shareToOtherApps()
        #expect(scenario.flow.step == nil)
        #expect(scenario.review.activity?.operationID == video.operationID)
        #expect(scenario.review.activity?.destination == nil, "no network: AirDrop, Messages, Files…")
        #expect(scenario.exporter.exports.count == 1, "the file Ready to travel made")
        #expect(scenario.flow.picked == [.tiktok])
        #expect(scenario.queues.queue(forTake: scenario.take.id) == nil, "no queue for a share sheet")
    }

    /// Sent from the sheet, the video counts once, as the icon's sheet did; nothing asks "Posted on…?".
    @Test func otherAppsCountsOneExportWhenTheFileLeaves() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        await scenario.flow.shareToOtherApps()
        let share = try #require(scenario.review.activity)
        scenario.review.activityFinished(.completed(activityType: "com.apple.UIKit.activity.AirDrop"), for: share)
        #expect(scenario.quota.exportsUsed == 1)
        #expect(scenario.flow.step == nil)
    }

    /// With no free exports left, "Your video is ready" asks first, on Ready to travel, as Save does.
    @Test func otherAppsWithNoFreeExportsLeftAsksForPro() async throws {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        await scenario.flow.shareToOtherApps()
        #expect(scenario.review.showsExportReady)
        #expect(scenario.review.activity == nil)
        #expect(scenario.flow.step == nil)
    }

    // MARK: - One export for every network

    /// The first video ever shared isn't copied into Photos unless asked; once one was shared, the switch starts on.
    @Test func photosStartsOffOnlyForTheFirstVideoShared() {
        let first = makeScenario()
        defer { first.defaults.tearDown() }
        #expect(!first.flow.alsoSavesToPhotos)
        first.milestones.recordShare(of: UUID(), platform: .tiktok, topic: nil)
        let later = ShareFlow(
            review: first.review, queues: first.queues, milestones: first.milestones,
            library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])), defaults: first.defaults.defaults, toast: ToastService()
        )
        #expect(later.alsoSavesToPhotos)
    }

    @Test func startingExportsOnceSavesToPhotosAndCountsOne() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.toggle(.reels)
        scenario.flow.toggle(.linkedin)
        scenario.flow.alsoSavesToPhotos = true
        await scenario.flow.start()
        #expect(scenario.exporter.exports.count == 1, "one file for the three networks")
        #expect(scenario.photos.savedURLs.count == 1)
        #expect(scenario.quota.exportsLeft(for: .free) == 2, "one export, not three")
        #expect(scenario.queues.queue(forTake: scenario.take.id)?.items.map(\.network) == [.tiktok, .reels, .linkedin])
        #expect(scenario.flow.step == .explainer, "two or more networks, the first time")
    }

    @Test func withoutSavingToPhotosNothingIsCountedUntilTheFileLeaves() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.alsoSavesToPhotos = false
        await scenario.flow.start()
        #expect(scenario.photos.savedURLs.isEmpty && scenario.quota.exportsUsed == 0)
        #expect(scenario.flow.step == .step(.tiktok), "one network: no explanation")
    }

    @Test func theExplanationIsShownTwiceAndThenNoMore() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        for round in 1...3 {
            scenario.flow.openPicker(with: try #require(await rendered(scenario)))
            if round == 1 { scenario.flow.toggle(.reels) }
            await scenario.flow.start()
            if round <= ShareFlow.explainerTimes {
                #expect(scenario.flow.step == .explainer, "round \(round)")
                scenario.flow.finishExplainer()
            } else {
                #expect(scenario.flow.step == .step(.tiktok), "round \(round)")
            }
            #expect(scenario.flow.step == .step(.tiktok))
        }
    }

    @Test func withNoFreeExportsLeftStartingAsksForProAndMakesNoQueue() async throws {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        await scenario.flow.start()
        #expect(scenario.review.showsExportReady)
        #expect(scenario.queues.queue(forTake: scenario.take.id) == nil)
        #expect(scenario.photos.savedURLs.isEmpty)
        #expect(scenario.flow.costLine?.isWarning == true)
    }

    /// Pro bought from "Your video is ready" over the networks: the queue goes on (one save to Photos, the first network's step), never a
    /// lone save that leaves the networks waiting and saves again at the next "Share".
    @Test func buyingProFromTheNetworksGoesOnWithTheQueue() async throws {
        final class Tier { var value = MembershipTier.free }
        let tier = Tier()
        let scenario = makeScenario(usedExports: UsagePolicy.freeExports) { tier.value }
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.alsoSavesToPhotos = true
        await scenario.flow.start()
        #expect(scenario.review.showsExportReady && scenario.queues.queue(forTake: scenario.take.id) == nil)
        tier.value = .subscriber
        await scenario.review.continueAfterPurchase()
        #expect(scenario.queues.queue(forTake: scenario.take.id)?.current != nil)
        #expect(scenario.photos.savedURLs.count == 1)
        #expect(scenario.flow.step != nil && scenario.flow.step != .picker)
    }

    /// Try again after the queue's start failed starts the queue, not only its export (which would save to Photos and stop, the networks waiting).
    @Test func tryAgainAfterAFailedStartStartsTheQueue() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.alsoSavesToPhotos = true
        scenario.photos.error = CocoaError(.fileWriteOutOfSpace)
        await scenario.flow.start()
        #expect(scenario.review.exportFailure != nil)
        #expect(scenario.queues.queue(forTake: scenario.take.id) == nil)
        scenario.photos.error = nil
        await scenario.review.retryFailedExport()
        #expect(scenario.queues.queue(forTake: scenario.take.id)?.current?.network == .tiktok)
        #expect(scenario.flow.step != nil && scenario.flow.step != .picker)
    }

    @Test func aVideoAlreadyCountedCostsNothingMoreToShare() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let video = try #require(await rendered(scenario))
        await scenario.review.save()
        scenario.flow.openPicker(with: video)
        #expect(scenario.flow.costLine?.text == "This video's export is already counted")
        let used = scenario.quota.exportsUsed
        await scenario.flow.start()
        #expect(scenario.quota.exportsUsed == used)
    }

    // MARK: - A network's turn

    /// The review opened again after Cue was relaunched: the queues read back from what was saved, and a new flow over them.
    private func relaunch(_ scenario: Scenario) -> ShareFlow {
        let flow = ShareFlow(
            review: scenario.review, queues: ShareQueueService(defaults: scenario.defaults.defaults), milestones: scenario.milestones,
            library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])), defaults: scenario.defaults.defaults, toast: scenario.toast
        )
        flow.settle = .zero
        flow.copies = { _ in }
        return flow
    }

    private func startedWithThree(_ scenario: Scenario) async throws {
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.toggle(.reels)
        scenario.flow.toggle(.linkedin)
        scenario.flow.alsoSavesToPhotos = true
        await scenario.flow.start()
        scenario.flow.finishExplainer()
    }

    /// A video with no post text (a freestyle take) leaves the creator's pasteboard alone.
    @Test func noPostTextCopiesNothing() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        var copied: [String] = []
        scenario.flow.copies = { copied.append($0) }
        try await startedWithThree(scenario)
        copied = []
        scenario.flow.caption = ""
        scenario.flow.copy()
        await scenario.flow.send(to: .tiktok)
        #expect(copied.isEmpty)
    }

    @Test func theStepCopiesTheCaption() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        var copied: [String] = []
        scenario.flow.copies = { copied.append($0) }
        try await startedWithThree(scenario)
        #expect(copied.last == scenario.review.postCaption && scenario.flow.caption == scenario.review.postCaption)
        scenario.flow.caption = "My own words"
        scenario.flow.copy()
        #expect(copied.last == "My own words")
    }

    @Test func aFinishedShareSheetAsksWhetherItWentLive() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok)
        scenario.review.activityFinished(.completed(activityType: "com.zhiliaoapp.musically.share"), for: share)
        // The flow answers a finished sheet from a task of its own.
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }
        #expect(scenario.flow.step == .confirm(.tiktok))
        #expect(scenario.review.celebration.map { if case .sentOff = $0 { true } else { false } } != true, "no send-off yet")
        #expect(scenario.milestones.shares == 0, "a share sheet is not a post")
    }

    /// The creator went into an app from the sheet and came back: Cue asks, as for any app. For TikTok, whose extension finishes on its own,
    /// that isn't a delivery: nothing is counted.
    @Test func comingBackFromAnAppTheSheetOpenedAsksWhetherItWentLive() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let counted = scenario.ledger.operation(id: operation)?.deliveries.count
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok)
        scenario.review.activityFinished(.wentToAnotherApp(activityType: nil), for: share)
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }
        #expect(scenario.flow.step == .confirm(.tiktok))
        #expect(scenario.ledger.operation(id: operation)?.deliveries.count == counted, "opening an app isn't a delivery")
    }

    /// "Yes, it's live" after an app the sheet opened and never finished in (no delivery): the video is out, so it leaves Ready to post. Only
    /// the take says so: no export is counted and no free one spent.
    @Test func aConfirmedPostNeverStaysReadyToPostAndCostsNothing() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.alsoSavesToPhotos = false
        await scenario.flow.start()
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok)
        scenario.review.activityFinished(.wentToAnotherApp(activityType: nil), for: share)
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }
        #expect(scenario.review.stage == .ready, "the app was opened: only the creator knows whether it went live")
        scenario.flow.confirmLive(.tiktok)
        #expect(scenario.review.stage == .shared)
        #expect(scenario.review.take?.isExported == true)
        #expect(scenario.quota.exportsUsed == 0)
        #expect(scenario.ledger.operation(id: operation)?.isCounted == false)
        #expect(scenario.ledger.operation(id: operation)?.deliveries.isEmpty == true)
    }

    /// Reels with post text goes through the share sheet: Instagram's extension opens Instagram and never finishes, and the sheet closes as the
    /// creator comes back. Going into Instagram from it is the delivery, as Instagram's own hand-off is.
    @Test func comingBackFromInstagramsExtensionCountsTheExportAndAsks() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.confirmLive(.tiktok)
        #expect(scenario.flow.step == .step(.reels))
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .reels)
        scenario.review.activityFinished(.wentToAnotherApp(activityType: nil), for: share)
        await Wait.until { scenario.flow.step == .confirm(.reels) }
        #expect(scenario.flow.step == .confirm(.reels))
        #expect(scenario.ledger.operation(id: operation)?.deliveries.contains(.activity(type: nil)) == true)
    }

    /// AirDrop, Save to Files or Messages took the file: that isn't TikTok, so Cue doesn't ask whether TikTok is live.
    @Test func anAppleActivityIsNotTheNetwork() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok)
        scenario.review.activityFinished(.completed(activityType: "com.apple.UIKit.activity.AirDrop"), for: share)
        await Wait.until { scenario.toast.message == "Shared · TikTok still waits" }
        #expect(scenario.flow.step == .step(.tiktok))
        #expect(scenario.toast.message == "Shared · TikTok still waits")
    }

    /// A share sheet that failed inside the queue says so (it used to go back to the step without a word).
    @Test func aFailedShareSheetSaysSoAndGoesBackToTheStep() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        scenario.review.activityFinished(.failed, for: ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok))
        #expect(scenario.toast.message == "Couldn’t share · Try again")
        try await Task.sleep(for: .milliseconds(50))
        #expect(scenario.flow.step == .step(.tiktok))
    }

    /// Reels by Instagram's own hand-off (the app opens with the video): no share sheet ends, and Cue still asks "Posted on Reels?" as the creator
    /// comes back.
    @Test func instagramsHandOffAsksWhetherItWentLive() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.sharing.routes[.reels] = .instagramHandoff(.reels)
        scenario.sharing.outcome = .opened
        try await startedWithThree(scenario)
        scenario.flow.confirmLive(.tiktok)
        #expect(scenario.flow.step == .step(.reels))
        await scenario.flow.send(to: .reels)
        await Wait.until { scenario.flow.step == .confirm(.reels) }
        #expect(scenario.flow.step == .confirm(.reels))
        #expect(scenario.milestones.records.first?.platforms == [.tiktok], "Reels lights only after its yes")
        scenario.flow.confirmLive(.reels)
        #expect(scenario.milestones.records.first?.platforms == [.tiktok, .reels])
    }

    /// The route is picked knowing whether the creator has post text to paste: Instagram's hand-off would wipe it (`ShareRouteResolver`).
    @Test func theRouteKnowsWhetherThereIsPostTextToKeep() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.caption = "My own words"
        await scenario.flow.send(to: .tiktok)
        #expect(scenario.sharing.postText[.tiktok] == true)
        scenario.flow.caption = ""
        await scenario.flow.send(to: .tiktok)
        #expect(scenario.sharing.postText[.tiktok] == false)
    }

    /// TikTok's Share Kit saying it has the video, or a draft, isn't a post: no send-off and no planet; the queue asks, and only a yes counts.
    @Test func tikToksReceivedIsNotAPost() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.sharing.routes[.tiktok] = .shareKit
        scenario.sharing.outcome = .pending
        try await startedWithThree(scenario)
        await scenario.flow.send(to: .tiktok)
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }
        scenario.sharing.finish?(.delivered(.tikTokShareKit))
        try await Task.sleep(for: .milliseconds(50))
        #expect(scenario.flow.step == .confirm(.tiktok))
        #expect(scenario.review.celebration.map { if case .sentOff = $0 { true } else { false } } != true, "no send-off before the yes")
        #expect(scenario.milestones.shares == 0)
    }

    /// TikTok calling back "cancelled" after Share Kit opened: back to the step, to send again.
    @Test func aCancelledHandOffGoesBackToTheStep() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.sharing.routes[.tiktok] = .shareKit
        scenario.sharing.outcome = .pending
        try await startedWithThree(scenario)
        await scenario.flow.send(to: .tiktok)
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }
        scenario.sharing.finish?(.cancelled)
        await Wait.until { scenario.flow.step == .step(.tiktok) }
        #expect(scenario.flow.step == .step(.tiktok))
    }

    /// A network already live is neither explained again nor started with.
    @Test func theExplanationListsOnlyWhatIsLeft() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        #expect(scenario.flow.explainerNetworks == [.tiktok, .reels, .linkedin])
        scenario.flow.confirmLive(.tiktok)
        #expect(scenario.flow.explainerNetworks == [.reels, .linkedin])
    }

    @Test func aCancelledShareSheetGoesBackToTheStep() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        scenario.review.activityFinished(.cancelled, for: ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok))
        // The step was already on screen, so there's nothing to wait for: the time only shows the flow's task doesn't move it on.
        try await Task.sleep(for: .milliseconds(50))
        #expect(scenario.flow.step == .step(.tiktok))
    }

    @Test func onlyYesCountsAndLightsThePlanet() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.notYet(.tiktok)
        #expect(scenario.flow.step == .step(.tiktok) && scenario.milestones.shares == 0)
        scenario.flow.confirmLive(.tiktok)
        #expect(scenario.milestones.shares == 1)
        #expect(scenario.milestones.records.first?.platforms == [.tiktok])
        #expect(scenario.flow.step == .step(.reels), "the next network comes up")
    }

    /// D4: the first confirmed network leaves Aurora due for the send-off, which tells it; more networks of the same video add nothing.
    @Test func aConfirmedPostLeavesItsMilestoneDueForTheSendOff() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        #expect(scenario.milestones.dueMilestone == nil)
        scenario.flow.confirmLive(.tiktok)
        #expect(scenario.milestones.dueMilestone == 1)
        scenario.flow.confirmLive(.reels)
        scenario.flow.confirmLive(.linkedin)
        #expect(scenario.finished.networks == [.tiktok, .reels, .linkedin])
        #expect(scenario.milestones.dueMilestone == 1 && scenario.milestones.shares == 1)
    }

    /// Saving to Photos finishes the export and spends a free one (owner, 09/11/2026), but it is not a post: no star, no milestone.
    @Test func savingToPhotosSpendsAnExportButIsNotAPost() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.review.save()
        #expect(scenario.photos.savedURLs.count == 1)
        #expect(scenario.quota.exportsUsed == 1)
        #expect(scenario.milestones.shares == 0 && scenario.milestones.dueMilestone == nil)
    }

    @Test func eachConfirmedNetworkAddsItsPlanetButTheVideoCountsOnce() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.confirmLive(.tiktok)
        scenario.flow.confirmLive(.reels)
        scenario.flow.confirmLive(.linkedin)
        #expect(scenario.milestones.shares == 1)
        #expect(scenario.milestones.records.first?.platforms == [.tiktok, .reels, .linkedin])
    }

    @Test func theSendOffPlaysWhenTheLastNetworkIsConfirmed() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.confirmLive(.tiktok)
        scenario.flow.postLater(.reels)
        scenario.flow.confirmLive(.linkedin)
        #expect(scenario.flow.step == nil)
        #expect(scenario.finished.networks == [.tiktok, .linkedin], "Reels was left for later: it is not in the send-off")
        #expect(scenario.queues.later(forTake: scenario.take.id).map(\.network) == [.reels])
    }

    @Test func ifNothingWentLiveThereIsNoSendOff() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.alsoSavesToPhotos = false
        await scenario.flow.start()
        scenario.flow.postLater(.tiktok)
        #expect(scenario.finished.networks == nil)
        #expect(scenario.toast.message == "Saved · continue anytime")
        #expect(scenario.milestones.shares == 0)
    }

    /// Share again with only the network already live: nothing is made or opened, the network left for later still waits, and Cue says why.
    @Test func sharingAgainOnlyWhereItIsLiveKeepsWhatWaitsAndSaysSo() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.toggle(.reels)
        scenario.flow.alsoSavesToPhotos = true
        await scenario.flow.start()
        scenario.flow.finishExplainer()
        scenario.flow.confirmLive(.tiktok)
        scenario.flow.postLater(.reels)
        scenario.finished.networks = nil
        let saved = scenario.photos.savedURLs.count

        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.toggle(.reels)
        #expect(scenario.flow.picked == [.tiktok])
        await scenario.flow.start()
        #expect(scenario.queues.later(forTake: scenario.take.id).map(\.network) == [.reels])
        #expect(scenario.flow.step == nil && scenario.finished.networks == nil)
        #expect(scenario.toast.message == "Already shared on the networks you chose")
        #expect(scenario.photos.savedURLs.count == saved, "no second copy in Photos")
    }

    /// The step says the route Send will take with the post text as it stands in the step: text typed there sends Reels by the share sheet.
    @Test func aNetworksStepFollowsThePostTextAsEdited() async throws {
        let scenario = makeScenario(platform: .reels)
        defer { scenario.defaults.tearDown() }
        scenario.flow.openPicker(with: try #require(await rendered(scenario)))
        scenario.flow.alsoSavesToPhotos = false
        await scenario.flow.start()
        #expect(scenario.flow.step == .step(.reels))
        scenario.flow.caption = "Three habits, one morning."
        _ = scenario.flow.route(for: .reels)
        #expect(scenario.sharing.postText[.reels] == true)
        scenario.flow.caption = ""
        _ = scenario.flow.route(for: .reels)
        #expect(scenario.sharing.postText[.reels] == false)
    }

    /// iOS ended Cue while the creator was posting in TikTok: back in Cue, Continue asks "Posted on TikTok?" rather than offering Send again,
    /// and only once it is answered does the step come back.
    @Test func aHandOffSurvivesARelaunch() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        await scenario.flow.send(to: .tiktok)
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok)
        scenario.review.activityFinished(.completed(activityType: "com.zhiliaoapp.musically.share"), for: share)
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }

        let relaunched = relaunch(scenario)
        await relaunched.resume()
        #expect(relaunched.step == .confirm(.tiktok))
        relaunched.notYet(.tiktok)
        #expect(relaunched.step == .step(.tiktok))
        let again = relaunch(scenario)
        await again.resume()
        #expect(again.step == .step(.tiktok), "answered: Send again")
    }

    /// Back to a video half posted: the networks open with the ones still waiting ticked (left for later, or paused), not the script's
    /// network that is already live.
    @Test func theNetworksOpenWithTheOnesStillWaitingTicked() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.confirmLive(.tiktok)
        scenario.flow.postLater(.reels)
        scenario.flow.close()
        let reopened = relaunch(scenario)
        reopened.openPicker(with: try #require(await rendered(scenario)))
        #expect(reopened.picked == [.reels, .linkedin])
    }

    /// ✕ on a step pauses: the network stays next, so the Continue posting card (it needs one pending) brings the queue back.
    @Test func closingPausesTheQueueAndTheCardBringsItBack() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.confirmLive(.tiktok)
        scenario.flow.close()
        #expect(scenario.flow.step == nil)
        #expect(scenario.queues.pending?.current?.network == .reels)
        #expect(scenario.queues.later(forTake: scenario.take.id).isEmpty)
        #expect(scenario.toast.message == "Saved · continue anytime")
    }

    /// An iPhone tells the sheet's binding it closed after Cue closed it (Send, Edit first): the queue stays as it was, and only a swipe down
    /// while a step is up pauses it.
    @Test func theSheetLeavingAfterSendOrEditFirstKeepsTheQueue() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        await scenario.flow.send(to: .tiktok)
        scenario.flow.sheetDismissed()
        #expect(scenario.queues.queue(forTake: scenario.take.id)?.current?.network == .tiktok)
        #expect(scenario.toast.message != "Saved · continue anytime")
        let operation = try #require(scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        let share = ActivityShare(operationID: operation, url: URL(filePath: "/tmp/x.mov"), destination: .tiktok)
        scenario.review.activityFinished(.completed(activityType: "com.zhiliaoapp.musically.share"), for: share)
        await Wait.until { scenario.flow.step == .confirm(.tiktok) }
        #expect(scenario.flow.step == .confirm(.tiktok), "Posted on TikTok? still comes")
        scenario.flow.confirmLive(.tiktok)

        scenario.flow.editFirst()
        scenario.flow.sheetDismissed()
        #expect(scenario.queues.queue(forTake: scenario.take.id)?.current?.network == .reels)
        #expect(scenario.queues.later(forTake: scenario.take.id).isEmpty)

        scenario.flow.step = .step(.reels)
        scenario.flow.sheetDismissed()
        #expect(scenario.flow.step == nil)
        #expect(scenario.queues.pending?.current?.network == .reels, "a swipe down pauses on Reels")
        #expect(scenario.toast.message == "Saved · continue anytime")
    }

    @Test func resumingBringsTheNetworkBackWithItsFile() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        scenario.flow.close()
        await scenario.flow.resume(.linkedin)
        #expect(scenario.flow.step == .step(.linkedin))
        #expect(scenario.queues.queue(forTake: scenario.take.id)?.current?.network == .linkedin)
    }

    @Test func anEditInsideTheQueueIsTheSameExport() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try await startedWithThree(scenario)
        #expect(scenario.quota.exportsUsed == 1)
        // The creator edits first: the file is made again with other settings, and nothing more is spent.
        scenario.review.setQuality(.uhd4K)
        scenario.review.burnsInCaptions = true
        let again = await scenario.review.prepare(alsoSavingToPhotos: false, continuing: scenario.queues.queue(forTake: scenario.take.id)?.operationID)
        #expect(again != nil)
        #expect(scenario.quota.exportsUsed == 1)
        #expect(scenario.exporter.exports.count >= 2)
    }
}
