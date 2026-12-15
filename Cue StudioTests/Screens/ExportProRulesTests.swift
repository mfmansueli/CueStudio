//
//  ExportProRulesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The owner's export rules (06/11/2026): 4K export is Cue Pro, a 4K recording exports in 1080p without it (the take and its edit untouched), the
/// quota is asked before any work, a corrected video is another export while the same video again costs nothing, and the editor's Done says when
/// the last free export is the one it would use.
@MainActor
@Suite("Export · Pro rules")
struct ExportProRulesTests {
    @MainActor
    private struct Scenario {
        let viewModel: TakeReviewViewModel
        let exporter: FakeVideoExporter
        let editor: FakeTakeEditor
        let quota: UsageQuotaService
        let ledger: ExportLedgerService
        let takes: TakeLibraryService
        let scheduler: FakeContinuedTaskScheduler
        let preferences: PreferencesService
        let defaults: TestDefaults
        let take: Take
        let plan: Plan

        var used: Int { quota.exportsUsed }
    }

    private final class Plan {
        var tier: MembershipTier
        init(_ tier: MembershipTier) { self.tier = tier }
    }

    private func makeScenario(
        tier: MembershipTier = .free, used: Int = 0, resolution: VideoResolution = .hd1080,
        edit: TakeEdit? = TakeEdit(sourceDuration: 20, aspect: .portrait)
    ) -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: "Okay, real talk.")
        var take = TestData.take(scriptID: script.id)
        take.resolution = resolution
        take.edit = edit
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let quota = UsageQuotaService(counter: FakeExportCountStore(count: used), defaults: defaults.defaults)
        let ledger = ExportLedgerService(store: FakeExportLedgerStore(), quota: quota)
        let exporter = FakeVideoExporter()
        let editor = FakeTakeEditor()
        let scheduler = FakeContinuedTaskScheduler()
        let preferences = PreferencesService(defaults: defaults.defaults)
        let plan = Plan(tier)
        let viewModel = TakeReviewViewModel(
            takeID: take.id, takes: takes, quota: quota, tier: { plan.tier }, exporter: exporter, photos: FakePhotoSaver(),
            sharing: FakeVideoSharing(), ledger: ledger, editing: editor, library: library, rules: TestData.rulesService(),
            profile: CreatorProfileService(defaults: defaults.defaults), preferences: preferences, drafts: FakeDraftStore(), toast: ToastService(),
            background: BackgroundExportRunner(scheduler: scheduler) { {} }
        )
        return Scenario(
            viewModel: viewModel, exporter: exporter, editor: editor, quota: quota, ledger: ledger, takes: takes, scheduler: scheduler,
            preferences: preferences, defaults: defaults, take: take, plan: plan
        )
    }

    private func readyVideo(_ viewModel: TakeReviewViewModel) -> ExportedVideo? {
        guard case .readyToTravel(let video)? = viewModel.celebration else { return nil }
        return video
    }

    // MARK: - 4K is Pro

    /// The quality picked is the next video's too (14.1-5): a Pro who picked 1080p for a 4K recording isn't put back on 4K; a kept 4K only applies
    /// where it fits.
    @Test func thePickedQualityIsKeptForTheNextVideo() {
        let first = makeScenario(tier: .subscriber, resolution: .uhd4K)
        defer { first.defaults.tearDown() }
        #expect(first.viewModel.quality == .uhd4K)
        first.viewModel.setQuality(.hd1080)
        #expect(first.preferences.exportQuality == .hd1080)
        let next = TakeReviewViewModel(
            takeID: first.take.id, takes: first.takes, quota: first.quota, tier: { .subscriber }, exporter: first.exporter, photos: FakePhotoSaver(),
            sharing: FakeVideoSharing(), ledger: first.ledger, editing: first.editor,
            library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])), rules: TestData.rulesService(),
            profile: CreatorProfileService(defaults: first.defaults.defaults), preferences: first.preferences, drafts: FakeDraftStore(),
            toast: ToastService()
        )
        #expect(next.quality == .hd1080)
        // A kept 4K without Pro (it lapsed) is 1080p.
        first.preferences.exportQuality = .uhd4K
        let lapsed = makeScenario(resolution: .uhd4K)
        defer { lapsed.defaults.tearDown() }
        lapsed.preferences.exportQuality = .uhd4K
        #expect(lapsed.viewModel.quality == .hd1080)
    }

    /// Without Pro, 4K isn't picked: "4K export is Cue Pro" asks, and the 4K recording is saved in 1080p.
    @Test func withoutProFourKAsksAndARecordingInFourKExportsInHD() async throws {
        let scenario = makeScenario(resolution: .uhd4K)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(viewModel.exportsFourKRecordingInHD)
        viewModel.setQuality(.uhd4K)
        #expect(viewModel.offersFourKPro)
        #expect(viewModel.quality == .hd1080 && viewModel.exportQuality == .hd1080)
        await viewModel.save()
        let options = try #require(scenario.exporter.exports.last)
        #expect(options.shortSide == 1080)
        #expect(readyVideo(viewModel)?.format.first == "1080P")
        // The recording stays as it was: only the file is smaller.
        #expect(scenario.takes.take(id: scenario.take.id)?.resolution == .uhd4K)
    }

    /// Only a 4K recording has a quality to pick: a 1080p one shows its own, with no "4K · Pro" that the file couldn't have.
    @Test func onlyAFourKRecordingChoosesItsQuality() {
        let hd = makeScenario(resolution: .hd1080)
        defer { hd.defaults.tearDown() }
        #expect(!hd.viewModel.choosesQuality)
        #expect(hd.viewModel.recordedResolutionLabel == "1080p")
        let uhd = makeScenario(resolution: .uhd4K)
        defer { uhd.defaults.tearDown() }
        #expect(uhd.viewModel.choosesQuality)
        // Without Pro it starts in 1080p; with Pro, in the recording's 4K.
        #expect(uhd.viewModel.exportQuality == .hd1080)
        let pro = makeScenario(tier: .subscriber, resolution: .uhd4K)
        defer { pro.defaults.tearDown() }
        #expect(pro.viewModel.exportQuality == .uhd4K)
    }

    @Test func proExportsAFourKRecordingInFourK() async throws {
        let scenario = makeScenario(tier: .subscriber, resolution: .uhd4K)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(!viewModel.exportsFourKRecordingInHD)
        viewModel.setQuality(.uhd4K)
        #expect(!viewModel.offersFourKPro && viewModel.exportQuality == .uhd4K)
        await viewModel.save()
        let options = try #require(scenario.exporter.exports.last)
        #expect(options.shortSide == nil, "4K keeps the recording's resolution")
        #expect(readyVideo(viewModel)?.format.first == "4K")
    }

    /// Pro bought from the question: the video goes in 4K. A plan that ends with 4K picked exports in 1080p, on a Try again or a share alike.
    @Test func buyingProFromTheQuestionPicksFourKAndAnEndedPlanExportsInHD() async throws {
        let scenario = makeScenario(resolution: .uhd4K)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        viewModel.setQuality(.uhd4K)
        viewModel.fourKProPurchased()
        #expect(viewModel.quality == .hd1080, "nothing bought, nothing changes")
        scenario.plan.tier = .subscriber
        viewModel.fourKProPurchased()
        #expect(viewModel.exportQuality == .uhd4K)
        scenario.plan.tier = .free
        #expect(viewModel.exportQuality == .hd1080)
        await viewModel.share(to: nil)
        #expect(scenario.exporter.exports.last?.shortSide == 1080)
    }

    @Test func aRecordingInHDHasNoFourKNote() {
        let scenario = makeScenario(resolution: .hd1080)
        defer { scenario.defaults.tearDown() }
        #expect(!scenario.viewModel.exportsFourKRecordingInHD)
    }

    // MARK: - The quota, before any work

    /// The last free export used, then the video corrected: the new edit is another export, and "Your video is ready" asks before the export
    /// starts (no "Exporting your video", no render, no captions heard).
    @Test func aCorrectedVideoWithNoExportsLeftAsksBeforeAnyWork() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.save()
        #expect(scenario.used == UsagePolicy.freeExports)
        #expect(scenario.scheduler.requests.count == 1)
        try scenario.takes.applyEdit(TakeEdit(sourceDuration: 25, aspect: .portrait), to: scenario.take.id)
        viewModel.burnsInCaptions = true
        await viewModel.save()
        #expect(viewModel.showsExportReady)
        #expect(scenario.scheduler.requests.count == 1, "no export started")
        #expect(scenario.exporter.exports.count == 1)
        #expect(scenario.editor.captionRequests == 0, "no captions made for a video that waits")
        #expect(viewModel.phase == .delivered(.photoLibrary(assetID: "asset-1")))
        #expect(scenario.preferences.exportsInFlight.isEmpty)
        #expect(scenario.used == UsagePolicy.freeExports)
    }

    /// The same edit again, with none left: no question, nothing counted (the take's file may be gone: made again, same export).
    @Test func theSameVideoAgainWithNoneLeftCostsNothing() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.save()
        // "Ready to travel" closed, then the review: its file goes.
        viewModel.celebration = nil
        viewModel.leave()
        await viewModel.save()
        #expect(!viewModel.showsExportReady)
        #expect(scenario.exporter.exports.count == 2, "made again: the file had gone")
        #expect(scenario.used == UsagePolicy.freeExports)
    }

    /// A video that asked for captions and had none to make (no speech) is counted once: the same video again, with none left, goes out
    /// with no question and nothing counted, as any video already out.
    @Test func aCountedVideoWithoutSpeechGoesOutAgainWithNoneLeft() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        scenario.editor.captionOutcome = .noSpeech
        let viewModel = scenario.viewModel
        viewModel.burnsInCaptions = true
        await viewModel.save()
        #expect(scenario.used == UsagePolicy.freeExports)
        #expect(scenario.takes.take(id: scenario.take.id)?.edit?.captions.isEmpty == true)
        // "Ready to travel" closed, then the review: its file goes.
        viewModel.celebration = nil
        viewModel.leave()
        await viewModel.save()
        #expect(!viewModel.showsExportReady)
        #expect(scenario.exporter.exports.count == 2, "made again: the file had gone")
        #expect(scenario.used == UsagePolicy.freeExports)
    }

    /// An edit made inside a "Share to universe" queue that already counted is the same export, even with no free exports left.
    @Test func anEditInsideACountedQueueCostsNothingWithNoneLeft() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        let first = try #require(await viewModel.prepare(alsoSavingToPhotos: true))
        #expect(scenario.used == UsagePolicy.freeExports)
        viewModel.queueOperation = { first.operationID }
        try scenario.takes.applyEdit(TakeEdit(sourceDuration: 25, aspect: .portrait), to: scenario.take.id)
        let second = try #require(await viewModel.prepare(alsoSavingToPhotos: false))
        #expect(!viewModel.showsExportReady)
        #expect(second.operationID != first.operationID)
        #expect(viewModel.isCounted(second))
        #expect(scenario.used == UsagePolicy.freeExports)
    }

    /// A counted queue that waits (a network left for later, ✕ on a step) covers only its own exports: Save, Share and the editor's Download of
    /// another edit of the take are another video, which asks for Pro with none left (SHARING.md §1.1, "dentro da fila").
    @Test func aPausedCountedQueueLeavesAnotherEditsSaveToTheQuota() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        let first = try #require(await viewModel.prepare(alsoSavingToPhotos: true))
        #expect(scenario.used == UsagePolicy.freeExports)
        // The queue stays stored for the take, as `ShareFlow` gives it, while a network waits.
        viewModel.queueOperation = { first.operationID }
        let corrected = TakeEdit(sourceDuration: 25, aspect: .portrait)
        try scenario.takes.applyEdit(corrected, to: scenario.take.id)
        #expect(viewModel.doneExportNote(for: corrected)?.tone == .exhausted, "Done says Download needs Pro")
        await viewModel.save()
        #expect(viewModel.showsExportReady)
        #expect(scenario.exporter.exports.count == 1, "nothing made for a video that waits for Pro")
        #expect(viewModel.savesToPhotos == 0)
        #expect(scenario.used == UsagePolicy.freeExports)
    }

    /// The queue started again after an edit (Edit first, then "Yes, share"): Ready to travel's file is made outside the queue, so nothing is
    /// counted for it there, and the queue takes that same file with its count, with none left and no second render.
    @Test func aCountedQueueStartedAgainTakesReadyToTravelsFileWithItsCount() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        let first = try #require(await viewModel.prepare(alsoSavingToPhotos: true))
        viewModel.queueOperation = { first.operationID }
        try scenario.takes.applyEdit(TakeEdit(sourceDuration: 25, aspect: .portrait), to: scenario.take.id)
        await viewModel.render()
        let ready = try #require(readyVideo(viewModel))
        #expect(!viewModel.isCounted(ready))
        #expect(viewModel.queueStartCostsNothing, "the networks' line says it is already counted")
        let started = try #require(await viewModel.prepare(alsoSavingToPhotos: true, continuing: first.operationID))
        #expect(!viewModel.showsExportReady)
        #expect(started.operationID == ready.operationID)
        #expect(viewModel.isCounted(started))
        #expect(scenario.exporter.exports.count == 2)
        #expect(scenario.used == UsagePolicy.freeExports)
    }

    // MARK: - Captions deleted in the editor

    /// Every caption line deleted in the editor (its switch reads off; the edit still says shown, with what was heard): the video goes out
    /// without captions, nothing is heard again nor written back into the take, and Done knows that very video is out.
    @Test func captionsDeletedInTheEditorStayOutOfTheVideo() async throws {
        var deleted = TakeEdit(sourceDuration: 20, aspect: .portrait)
        deleted.showsCaptions = true
        deleted.captionTranscript = CaptionTranscript(words: [], languageCode: "en")
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1, edit: deleted)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(!viewModel.burnsInCaptions)
        await viewModel.save()
        #expect(scenario.editor.captionRequests == 0, "nothing heard again")
        #expect(scenario.exporter.exports.first?.burnsInCaptions == false)
        #expect(scenario.takes.take(id: scenario.take.id)?.edit?.captions.isEmpty == true, "no lines written back into the take")
        #expect(scenario.used == UsagePolicy.freeExports)
        #expect(viewModel.doneExportNote(for: deleted) == nil, "that very video is out")
    }

    // MARK: - Done's line

    @Test func doneSaysTheLastFreeExportAndNoneLeftOnlyWhenItCosts() async throws {
        let scenario = makeScenario(used: UsagePolicy.freeExports - 1)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        let edit = try #require(scenario.take.edit)
        #expect(viewModel.doneExportNote(for: edit) == FreeExportLabels.meter(left: 1))
        #expect(viewModel.doneExportNote(for: edit)?.text == "LAST FREE EXPORT")
        await viewModel.save()
        // That very video is out: Done says nothing about it.
        #expect(viewModel.doneExportNote(for: edit) == nil)
        // A corrected one would need Pro.
        let corrected = TakeEdit(sourceDuration: 25, aspect: .portrait)
        #expect(viewModel.doneExportNote(for: corrected)?.tone == .exhausted)
        #expect(viewModel.doneExportNote(for: corrected)?.text == "0 OF 3 LEFT · EXPORT WITH PRO")
    }

    @Test(arguments: [MembershipTier.subscriber, .free])
    func doneSaysNothingOnProOrWithExportsToSpare(tier: MembershipTier) throws {
        let scenario = makeScenario(tier: tier, used: 0)
        defer { scenario.defaults.tearDown() }
        let edit = try #require(scenario.take.edit)
        #expect(scenario.viewModel.doneExportNote(for: edit) == nil)
    }
}
