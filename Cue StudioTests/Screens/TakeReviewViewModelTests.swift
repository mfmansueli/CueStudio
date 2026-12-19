//
//  TakeReviewViewModelTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("TakeReviewViewModel")
struct TakeReviewViewModelTests {
    private struct Scenario {
        let viewModel: TakeReviewViewModel
        let exporter: FakeVideoExporter
        let photos: FakePhotoSaver
        let sharing: FakeVideoSharing
        let ledger: ExportLedgerService
        let editor: FakeTakeEditor
        let quota: UsageQuotaService
        let takes: TakeLibraryService
        let toast: ToastService
        let defaults: TestDefaults
    }

    /// A plan that can change mid-test, like buying Pro from the paywall.
    private final class Plan {
        var tier: MembershipTier
        init(_ tier: MembershipTier) { self.tier = tier }
    }

    private func makeScenario(tier: MembershipTier = .free, usedExports: Int = 0, take: Take? = nil, type: ScriptType? = nil) -> Scenario {
        makeScenario(plan: Plan(tier), usedExports: usedExports, take: take, type: type)
    }

    private func makeScenario(plan: Plan, usedExports: Int = 0, take: Take? = nil, type: ScriptType? = nil) -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: "Okay, real talk.", type: type)
        let take = take ?? TestData.take(scriptID: script.id)
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let quota = UsageQuotaService(counter: FakeExportCountStore(count: usedExports), defaults: defaults.defaults)
        let exporter = FakeVideoExporter()
        let photos = FakePhotoSaver()
        let sharing = FakeVideoSharing()
        let ledger = ExportLedgerService(store: FakeExportLedgerStore(), quota: quota)
        let editor = FakeTakeEditor()
        let toast = ToastService()
        let viewModel = TakeReviewViewModel(
            takeID: take.id, takes: takes, quota: quota, tier: { plan.tier },
            exporter: exporter, photos: photos, sharing: sharing, ledger: ledger, editing: editor, library: library,
            rules: TestData.rulesService(), profile: CreatorProfileService(defaults: defaults.defaults),
            preferences: PreferencesService(defaults: defaults.defaults), drafts: FakeDraftStore(), toast: toast
        )
        return Scenario(
            viewModel: viewModel, exporter: exporter, photos: photos, sharing: sharing, ledger: ledger, editor: editor,
            quota: quota, takes: takes, toast: toast, defaults: defaults
        )
    }

    @Test func freeSaveIsCounted() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.save()
        #expect(scenario.exporter.exports == [ExportOptions(aspect: .portrait)])
        #expect(scenario.photos.savedURLs.count == 1)
        #expect(scenario.quota.exportsLeft(for: .free) == 2)
        // No toast: the button says it was saved, and the count is on the meter (`exportLabel`).
        #expect(scenario.toast.message == nil)
        #expect(scenario.viewModel.exportLabel == FreeExportLabels.Label(text: "2 OF 3 FREE EXPORTS LEFT", tone: .quiet))
    }

    @Test func pastTheFreeExportsYourVideoIsReadyAsksAndNothingExports() async {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.save()
        #expect(scenario.viewModel.showsExportReady)
        #expect(scenario.viewModel.paywall == nil)
        #expect(scenario.exporter.exports.isEmpty)
        #expect(scenario.photos.savedURLs.isEmpty)
        #expect(scenario.viewModel.exportLabel == FreeExportLabels.Label(text: "0 OF 3 FREE EXPORTS LEFT", tone: .exhausted))
    }

    /// "Not now", the close button and a swipe down are the same answer: the take stays ready and says to export with Pro.
    @Test func notNowKeepsTheTakeReadyAndSaysSo() async {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.save()
        scenario.viewModel.declineExport()
        #expect(!scenario.viewModel.showsExportReady)
        #expect(scenario.toast.message == "Saved in Takes · export with Pro anytime")
        #expect(scenario.viewModel.exportLabel.text == "READY · EXPORT WITH PRO")
        #expect(scenario.viewModel.paywall == nil)
        await scenario.viewModel.continueAfterPurchase()
        #expect(scenario.exporter.exports.isEmpty, "the export that was asked for is dropped")
        // The next attempt asks again, with the plain label back.
        await scenario.viewModel.save()
        #expect(scenario.viewModel.showsExportReady)
        #expect(scenario.viewModel.exportLabel.text == "0 OF 3 FREE EXPORTS LEFT")
    }

    @Test func exportWithProOpensTheCalmPro() async {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.proDelay = .zero
        await scenario.viewModel.save()
        await scenario.viewModel.openProFromExportReady()
        #expect(!scenario.viewModel.showsExportReady)
        #expect(scenario.viewModel.paywall == .export)
    }

    @Test func subscriberExportsAreUncounted() async {
        let scenario = makeScenario(tier: .subscriber, usedExports: 5)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.save()
        #expect(scenario.exporter.exports.count == 1)
        #expect(scenario.toast.message == nil)
        #expect(scenario.viewModel.exportLabel == FreeExportLabels.Label(text: "PRO · UNLIMITED EXPORTS", tone: .quiet))
        #expect(scenario.quota.exportsUsed == 5)
    }

    @Test func subscribingFinishesTheExport() async {
        let plan = Plan(.free)
        let scenario = makeScenario(plan: plan, usedExports: 5)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.proDelay = .zero
        await scenario.viewModel.save()
        await scenario.viewModel.openProFromExportReady()
        #expect(scenario.viewModel.paywall == .export)
        plan.tier = .subscriber
        await scenario.viewModel.continueAfterPurchase()
        #expect(scenario.exporter.exports == [ExportOptions(aspect: .portrait)])
        #expect(scenario.photos.savedURLs.count == 1)
    }

    @Test func closingThePaywallExportsNothing() async {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.proDelay = .zero
        await scenario.viewModel.save()
        await scenario.viewModel.openProFromExportReady()
        scenario.viewModel.paywall = nil
        await scenario.viewModel.continueAfterPurchase()
        #expect(scenario.exporter.exports.isEmpty)
        #expect(scenario.viewModel.paywall == nil)
    }

    @Test func moreHandsTheFileToTheShareSheet() async {
        let scenario = makeScenario(tier: .subscriber)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.share(to: nil)
        #expect(scenario.viewModel.activity != nil)
        #expect(scenario.photos.savedURLs.isEmpty)
    }

    @Test func sharingToAPlatformWithoutADirectRouteSavesThenOpensItsApp() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.showsShareSheet = true
        await scenario.viewModel.share(to: .reels)
        #expect(scenario.photos.savedURLs.count == 1)
        #expect(scenario.sharing.sent.map(\.destination) == [.reels])
        #expect(scenario.viewModel.activity == nil)
        #expect(!scenario.viewModel.showsShareSheet)
        // Opened is not delivered: the video is ready in Photos, nothing says it arrived.
        #expect(scenario.toast.message == "Ready to post on Reels · 2 of 3 free exports left")
        guard case .readyToTravel? = scenario.viewModel.celebration else {
            Issue.record("Expected Ready to travel, got \(String(describing: scenario.viewModel.celebration))")
            return
        }
        #expect(scenario.viewModel.take?.isExported == true)
    }

    @Test func aMissingAppFallsBackToTheShareSheet() async {
        let scenario = makeScenario(tier: .subscriber)
        defer { scenario.defaults.tearDown() }
        scenario.sharing.routes[.tiktok] = .activitySheet
        scenario.viewModel.showsShareSheet = true
        await scenario.viewModel.share(to: .tiktok)
        #expect(scenario.photos.savedURLs.isEmpty)
        #expect(scenario.viewModel.activity?.destination == .tiktok)
        // The system share sheet opens on top of Share to.
        #expect(scenario.viewModel.showsShareSheet)
    }

    @Test func sharingPastTheFreeLimitAsksFirst() async {
        let scenario = makeScenario(usedExports: 5)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.share(to: .shorts)
        #expect(scenario.viewModel.showsExportReady)
        #expect(scenario.sharing.sent.isEmpty)
        #expect(scenario.exporter.exports.isEmpty)
    }

    @Test func burnInCaptionsUsesTheVoiceAndCachesItWithoutMarkingAnEdit() async {
        let scenario = makeScenario(tier: .subscriber)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.burnsInCaptions = true
        await scenario.viewModel.share(to: .tiktok)
        let options = scenario.exporter.exports.first
        #expect(options?.burnsInCaptions == true)
        #expect(options?.edit?.showsCaptions == true)
        #expect(options?.edit?.voiceProcessing.isNeeded == false)
        #expect(options?.edit?.captions == scenario.editor.captions)
        #expect(scenario.editor.captionScript == "Okay, real talk.")
        #expect(scenario.viewModel.take?.edit?.captions == scenario.editor.captions)
        #expect(scenario.viewModel.take?.edit?.captionTranscript != nil)
        #expect(scenario.viewModel.take?.isEdited == false)
        await scenario.viewModel.share(to: .tiktok)
        #expect(scenario.editor.captionRequests == 1)
    }

    @Test func exportDefaultsFollowSavedCaptionVisibility() {
        var take = TestData.take(scriptID: nil)
        var edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        edit.showsCaptions = true
        edit.captions = [CaptionCue(text: "Okay, real talk.", start: 0, end: 1.5)]
        take.edit = edit
        let shown = makeScenario(tier: .subscriber, take: take)
        defer { shown.defaults.tearDown() }
        #expect(shown.viewModel.burnsInCaptions)
        edit.showsCaptions = false
        take.edit = edit
        let hidden = makeScenario(tier: .subscriber, take: take)
        defer { hidden.defaults.tearDown() }
        #expect(!hidden.viewModel.burnsInCaptions)
    }

    @Test func exportStartsWithTheCaptionLanguageTheEditorShows() {
        var take = TestData.take(scriptID: nil)
        var edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        edit.showsCaptions = true
        edit.captionDisplay = .translation(.english)
        take.edit = edit
        let translated = makeScenario(tier: .subscriber, take: take)
        defer { translated.defaults.tearDown() }
        #expect(translated.viewModel.exportCaptionDisplay == .translation(.english))
        take.edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        let plain = makeScenario(tier: .subscriber, take: take)
        defer { plain.defaults.tearDown() }
        #expect(plain.viewModel.exportCaptionDisplay == .original)
    }

    /// D11: one state for the video's exports, starting from the editor; a different pick is for the export only, says so, and never changes
    /// the saved edit; once the editor changes its captions, the export follows the editor again.
    @Test func exportOptionsStartFromTheEditorAndNeverChangeTheEdit() async throws {
        var take = TestData.take(scriptID: nil)
        var edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        edit.showsCaptions = true
        let cue = CaptionCue(text: "Meu.", start: 0, end: 1)
        edit.captions = [cue]
        let line = TranslatedCaptionLine(cueIDs: [cue.id], sourceText: cue.text, text: "Mine.", start: cue.start, end: cue.end)
        edit.captionTranslations = [CaptionTranslation(language: .english, lines: [line])]
        edit.captionDisplay = .translation(.english)
        take.edit = edit
        let scenario = makeScenario(tier: .subscriber, take: take)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(viewModel.outputDifference(for: edit) == nil)
        #expect(viewModel.outputSummary(for: edit) == BidiText.list(["1080p", "captions on"]))
        #expect(viewModel.effectiveQualityLabel == "1080p")
        // Both languages for this export only: Save uses it, the edit stays in English.
        viewModel.setOutput(ExportOutputChoice(burnsInCaptions: true, captionDisplay: .bilingual(.english)), for: edit)
        #expect(viewModel.exportCaptionDisplay == .bilingual(.english))
        #expect(viewModel.outputDifference(for: edit) == .otherLanguage)
        await viewModel.save()
        #expect(scenario.exporter.exports.last?.edit?.captionDisplay == .bilingual(.english))
        #expect(viewModel.take?.edit?.captionDisplay == .translation(.english))
        // No captions in the file: said, and the edit keeps them.
        viewModel.burnsInCaptions = false
        #expect(viewModel.outputDifference(for: viewModel.take?.edit) == .removesCaptions)
        #expect(viewModel.outputSummary(for: viewModel.take?.edit) == BidiText.list(["1080p", "no captions"]))
        #expect(viewModel.take?.edit?.showsCaptions == true)
        // The editor hides its captions in a new version: the export starts from it again (no captions, no difference).
        var hidden = try #require(viewModel.take?.edit)
        hidden.showsCaptions = false
        try viewModel.takes.applyEdit(hidden, to: take.id)
        #expect(!viewModel.burnsInCaptions)
        #expect(viewModel.outputDifference(for: hidden) == nil)
        // Picking the editor's own again forgets the pick.
        viewModel.burnsInCaptions = true
        viewModel.burnsInCaptions = false
        #expect(viewModel.pickedOutput == nil)
    }

    /// Under the switch, where the captions come from (owner, 17/12/2026): the edit's lines, shown or hidden in the editor, or heard at export when
    /// it has none; nothing while no captions go in.
    @Test func theCaptionsSayWhereTheyComeFrom() throws {
        var take = TestData.take(scriptID: nil)
        var edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        edit.showsCaptions = true
        edit.captions = [CaptionCue(text: "Okay, real talk.", start: 0, end: 1.5)]
        take.edit = edit
        let scenario = makeScenario(tier: .subscriber, take: take)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(viewModel.captionSource(for: edit) == .edit)
        // Hidden in the editor, turned on here: still the edit's own lines.
        var hidden = edit
        hidden.showsCaptions = false
        viewModel.setOutput(ExportOutputChoice(burnsInCaptions: true, captionDisplay: .original), for: hidden)
        #expect(viewModel.captionSource(for: hidden) == .edit)
        // Every line deleted, or never captioned: made at export.
        var deleted = edit
        deleted.captions = []
        viewModel.setOutput(ExportOutputChoice(burnsInCaptions: true, captionDisplay: .original), for: deleted)
        #expect(viewModel.captionSource(for: deleted) == .listening)
        viewModel.setOutput(ExportOutputChoice(burnsInCaptions: true, captionDisplay: .original), for: nil)
        #expect(viewModel.captionSource(for: nil) == .listening)
        // Off: nothing to say.
        viewModel.setOutput(ExportOutputChoice(burnsInCaptions: false, captionDisplay: .original), for: edit)
        #expect(viewModel.captionSource(for: edit) == nil)
    }

    /// Done's options are about the edit it is about to save: a pick there holds once that edit is saved.
    @Test func donesPickHoldsForTheEditItSaves() throws {
        let take = TestData.take(scriptID: nil)
        let scenario = makeScenario(tier: .subscriber, take: take)
        defer { scenario.defaults.tearDown() }
        var unsaved = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        unsaved.showsCaptions = true
        unsaved.captions = [CaptionCue(text: "Okay, real talk.", start: 0, end: 1.5)]
        scenario.viewModel.setOutput(ExportOutputChoice(burnsInCaptions: false, captionDisplay: .original), for: unsaved)
        // Before Done saves it, the review's own (no edit) is untouched.
        #expect(!scenario.viewModel.burnsInCaptions)
        #expect(scenario.viewModel.outputDifference(for: nil) == nil)
        try scenario.viewModel.takes.applyEdit(unsaved, to: take.id)
        #expect(!scenario.viewModel.burnsInCaptions)
        #expect(scenario.viewModel.outputDifference(for: unsaved) == .removesCaptions)
    }

    /// Bug 10: a landscape 1080p recording at 9:16 exports 606×1080 (never enlarged), and the quiet lines say so instead of "1080p"; in its
    /// own shape it says 1080p.
    @Test func theSummarySaysTheRealSizeWhenTheCropMakesItSmaller() {
        var take = TestData.take(scriptID: nil)
        take.origin = .imported
        take.aspect = .landscape
        var edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        edit.showsCaptions = true
        edit.captions = [CaptionCue(text: "Okay, real talk.", start: 0, end: 1.5)]
        take.edit = edit
        let scenario = makeScenario(tier: .subscriber, take: take)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        // An imported video's shape is only known from its file.
        #expect(viewModel.outputSummary(for: edit) == BidiText.list(["1080p", "captions on"]))
        viewModel.recordingUprightSize = CGSize(width: 1920, height: 1080)
        #expect(viewModel.outputSummary(for: edit) == BidiText.list(["606×1080", "captions on"]))
        #expect(viewModel.outputSizeNote(for: edit) == "This format exports at 606×1080 · never enlarged")
        var vertical = edit
        vertical.aspect = .vertical
        #expect(viewModel.outputSizeLabel(for: vertical) == "864×1080")
        var own = edit
        own.aspect = .landscape
        #expect(viewModel.outputSummary(for: own) == BidiText.list(["1080p", "captions on"]))
        #expect(viewModel.outputSizeNote(for: own) == nil)
    }

    /// A Cue recording is the whole portrait sensor: 16:9 from it is 1080×606, said before its file is read; 4:5 keeps 1080 across.
    @Test func aCueRecordingAtSixteenByNineSaysItsSize() {
        var take = TestData.take(scriptID: nil)
        take.edit = TakeEdit(sourceDuration: take.duration, aspect: .landscape)
        let scenario = makeScenario(take: take)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.outputSizeLabel(for: take.edit) == "1080×606")
        #expect(scenario.viewModel.outputSizeLabel(for: TakeEdit(sourceDuration: take.duration, aspect: .vertical)) == "1080p")
    }

    @Test func burnInCaptionsKeepsTheEditsCaptions() async {
        var take = TestData.take(scriptID: nil)
        var edit = TakeEdit(sourceDuration: take.duration, aspect: .portrait)
        edit.captions = [CaptionCue(text: "Mine.", start: 0, end: 1)]
        take.edit = edit
        let scenario = makeScenario(tier: .subscriber, take: take)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.burnsInCaptions = true
        await scenario.viewModel.save()
        #expect(scenario.exporter.exports.first?.edit?.captions.map(\.text) == ["Mine."])
        #expect(scenario.editor.captionScript == nil)
    }

    /// 4K export is Cue Pro (owner, 06/11/2026): without it the picker asks ("4K export is Cue Pro") and keeps 1080p, and no paywall opens by
    /// itself.
    @Test func fourKIsProOnly() {
        let free = makeScenario()
        defer { free.defaults.tearDown() }
        free.viewModel.setQuality(.uhd4K)
        #expect(free.viewModel.quality == .hd1080)
        #expect(free.viewModel.offersFourKPro)
        #expect(free.viewModel.paywall == nil)
    }

    /// What "Ready to travel" says the saved file is: "1080P · 9:16".
    private func savedFormat(_ viewModel: TakeReviewViewModel) -> String? {
        guard case .readyToTravel(let video)? = viewModel.celebration else { return nil }
        return video.format.joined(separator: " · ")
    }

    @Test func qualityOnlyScalesDown() async {
        var take = TestData.take(scriptID: nil)
        take.resolution = .uhd4K
        let scenario = makeScenario(tier: .subscriber, take: take)
        defer { scenario.defaults.tearDown() }
        // With Pro a 4K recording starts in 4K; 1080p scales it down.
        #expect(scenario.viewModel.exportQuality == .uhd4K)
        await scenario.viewModel.save()
        #expect(scenario.exporter.exports.last?.shortSide == nil)
        #expect(savedFormat(scenario.viewModel) == "4K · 9:16")

        scenario.viewModel.setQuality(.hd1080)
        await scenario.viewModel.save()
        #expect(scenario.exporter.exports.last?.shortSide == 1080)
        #expect(savedFormat(scenario.viewModel) == "1080P · 9:16")
    }

    @Test func fourKOfA1080pTakeStays1080p() async {
        let scenario = makeScenario(tier: .subscriber)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.setQuality(.uhd4K)
        await scenario.viewModel.save()
        #expect(savedFormat(scenario.viewModel) == "1080P · 9:16")
    }

    @Test func markingTheBestTake() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.toggleBest()
        #expect(scenario.viewModel.take?.isBest == true)
        #expect(scenario.toast.message == "Marked as best")
    }

    @Test func savingMarksTheTakeShared() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.take?.isExported == false)
        await scenario.viewModel.save()
        #expect(scenario.viewModel.take?.isExported == true)
    }

    // MARK: - Best take

    /// Three takes of a script that reads in about 30 s: one stopped early, one on time, one long.
    private func makeBestTakeScenario(tier: MembershipTier) -> (viewModel: TakeReviewViewModel, takes: [Take], toast: ToastService, defaults: TestDefaults) {
        let defaults = TestDefaults()
        let script = TestData.script(text: Array(repeating: "word", count: 75).joined(separator: " "))
        let durations: [TimeInterval] = [12, 31, 45]
        let all = durations.enumerated().map { index, duration in
            var take = TestData.take(scriptID: script.id, number: index + 1, recordedAt: TestData.now.addingTimeInterval(Double(index) * 60))
            take.duration = duration
            return take
        }
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: all))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let toast = ToastService()
        let quota = UsageQuotaService(counter: FakeExportCountStore(), defaults: defaults.defaults)
        let viewModel = TakeReviewViewModel(
            takeID: all[0].id, takes: takes, quota: quota, tier: { tier },
            exporter: FakeVideoExporter(), photos: FakePhotoSaver(), sharing: FakeVideoSharing(),
            ledger: ExportLedgerService(store: FakeExportLedgerStore(), quota: quota), editing: FakeTakeEditor(),
            library: library, rules: TestData.rulesService(), profile: CreatorProfileService(defaults: defaults.defaults),
            preferences: PreferencesService(defaults: defaults.defaults), drafts: FakeDraftStore(), toast: toast
        )
        return (viewModel, all, toast, defaults)
    }

    @Test func suggestsTheCompleteTakeClosestToTheScript() {
        let scenario = makeBestTakeScenario(tier: .free)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.offersBestSuggestion)
        let proposal = scenario.viewModel.bestProposal()
        #expect(proposal?.best.id == scenario.takes[1].id)
        #expect(proposal?.takes.count == scenario.takes.count)
        // A suggestion, not a pick: the creator decides with "Use take 2".
        #expect(scenario.viewModel.siblings.allSatisfy { !$0.isBest })
        scenario.viewModel.markBest(scenario.takes[1])
        #expect(scenario.viewModel.siblings.filter(\.isBest).map(\.id) == [scenario.takes[1].id])
        #expect(scenario.toast.message == "Marked as best · now in Ready to post")
    }

    /// The review's star: given, the video is ready and the list goes to it; taken off, it is to pick again and the list follows.
    @Test func theStarSaysWhereTheVideoIsGivenAndTakenOff() {
        let scenario = makeBestTakeScenario(tier: .free)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.toggleBest())
        #expect(scenario.toast.message == "Marked as best · now in Ready to post")
        #expect(scenario.viewModel.toggleBest())
        #expect(scenario.toast.message == "Back in Pick a take")
        #expect(scenario.viewModel.siblings.allSatisfy { !$0.isBest })
    }

    /// From the review, as from Takes: the other takes go at the tap and the best stays.
    @Test func theReviewsStarOffersTheOtherTakes() throws {
        let scenario = makeBestTakeScenario(tier: .free)
        defer { scenario.defaults.tearDown() }
        let files = scenario.takes.map { URL.temporaryDirectory.appending(path: $0.fileName) }
        defer { for file in files { try? FileManager.default.removeItem(at: file) } }
        for file in files { try Data(count: 1_000).write(to: file) }
        var gone: Set<UUID> = []
        scenario.viewModel.markBest(scenario.takes[1], onDeletedOthers: { _, others in gone = others })
        #expect(scenario.toast.action?.title.hasPrefix("Delete 2 other takes ·") == true)
        scenario.toast.perform(scenario.toast.action)
        #expect(gone == [scenario.takes[0].id, scenario.takes[2].id])
        #expect(scenario.toast.message == "2 takes deleted")
    }

    @Test func aSingleTakeHasNothingToCompare() {
        let scenario = makeScenario(tier: .subscriber)
        defer { scenario.defaults.tearDown() }
        #expect(!scenario.viewModel.offersBestSuggestion)
    }

    @Test func deletingShowsTheNewestSiblingNext() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let script = UUID()
        let first = TestData.take(scriptID: script, number: 1)
        let second = TestData.take(scriptID: script, number: 2)
        let third = TestData.take(scriptID: script, number: 3)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [first, second, third]))
        takes.load()
        let quota = UsageQuotaService(counter: FakeExportCountStore(), defaults: defaults.defaults)
        let viewModel = TakeReviewViewModel(
            takeID: second.id, takes: takes, quota: quota, tier: { .free },
            exporter: FakeVideoExporter(), photos: FakePhotoSaver(), sharing: FakeVideoSharing(),
            ledger: ExportLedgerService(store: FakeExportLedgerStore(), quota: quota), editing: FakeTakeEditor(),
            library: ScriptLibraryService(repository: FakeScriptRepository()), rules: TestData.rulesService(),
            profile: CreatorProfileService(defaults: defaults.defaults), preferences: PreferencesService(defaults: defaults.defaults), drafts: FakeDraftStore(),
            toast: ToastService()
        )
        #expect(viewModel.siblings.map(\.number) == [1, 2, 3])
        #expect(viewModel.delete()?.id == third.id)
        #expect(takes.takes.count == 2)
    }

    @Test func deletingTheLastTakeLeavesTheReview() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.delete() == nil)
        #expect(scenario.takes.takes.isEmpty)
        #expect(scenario.toast.message == "Take deleted")
    }

    @Test func deleteIsUndoneWithinTheToastAndTheVideoGoesAfterwards() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        _ = scenario.viewModel.delete()
        #expect(scenario.takes.takes.isEmpty)
        let action = try #require(scenario.toast.action)
        action.perform()
        #expect(scenario.takes.takes.count == 1)
    }

    /// Undo hands the take it put back to the review, which shows it again instead of staying on the take shown after the delete.
    @Test func undoHandsBackTheDeletedTake() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let deleted = try #require(scenario.viewModel.take)
        var restored: Take?
        _ = scenario.viewModel.delete { restored = $0 }
        #expect(restored == nil)
        try #require(scenario.toast.action).perform()
        #expect(restored?.id == deleted.id)
    }

    /// The take on screen thrown away from Before you edit, over the review: the review goes on with another of the video, and back with Undo.
    @Test func theReviewGoesOnWithAnotherTakeInPlace() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let first = try #require(scenario.viewModel.take)
        let other = TestData.take(scriptID: first.scriptID, number: 2)
        scenario.takes.restore(TakeLibraryService.RemovedTake(take: other, position: 0))
        let removed = try #require(scenario.takes.remove(first.id))
        #expect(scenario.viewModel.take == nil)
        scenario.viewModel.goOn(with: other)
        #expect(scenario.viewModel.take?.id == other.id && scenario.viewModel.siblings.map(\.number) == [2])
        scenario.takes.restore(removed)
        scenario.viewModel.goOn(with: first)
        #expect(scenario.viewModel.take?.id == first.id && scenario.viewModel.siblings.map(\.number) == [1, 2])
    }

    @Test func aRefusedPhotosPermissionShowsTheCardAndNoToast() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.photos.error = PhotoLibraryError.notAuthorized
        var failures: [EditorFailureReport] = []
        scenario.viewModel.reportFailure = { failures.append($0) }
        await scenario.viewModel.save()
        #expect(scenario.viewModel.photosDenied)
        #expect(scenario.toast.message == nil)
        // The creator's own choice isn't a failure.
        #expect(failures.isEmpty)
    }

    @Test func aFailedExportDoesNotCountAndSaysSo() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.exporter.error = URLError(.unknown)
        var failures: [EditorFailureReport] = []
        scenario.viewModel.reportFailure = { failures.append($0) }
        await scenario.viewModel.save()
        // The card stays in the place of the export, with Try again; no toast that would go away.
        #expect(scenario.toast.message == nil)
        #expect(scenario.viewModel.exportFailure?.line == "Nothing was counted, and your take is safe.")
        #expect(failures.map(\.operation) == ["export"])
        #expect(failures.first?.reason == "NSURLErrorDomain -1")
        #expect(scenario.quota.exportsLeft(for: .free) == 3)
        #expect(!scenario.viewModel.photosDenied)
    }

    @Test func aRefusedPhotosSaveDoesNotCountTheExportEither() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.photos.error = PhotoLibraryError.notAuthorized
        await scenario.viewModel.save()
        #expect(scenario.quota.exportsLeft(for: .free) == 3)
    }

    @Test func aSponsoredVideoCarriesHashtagAdAndOthersDoNot() async {
        let ad = makeScenario(type: .ad)
        defer { ad.defaults.tearDown() }
        var copied: [String] = []
        ad.viewModel.copiesCaption = { copied.append($0) }
        #expect(ad.viewModel.isSponsored)
        await ad.viewModel.save()
        #expect(copied == ["#ad"])
        let plain = makeScenario()
        defer { plain.defaults.tearDown() }
        plain.viewModel.copiesCaption = { copied.append($0) }
        #expect(!plain.viewModel.isSponsored)
        await plain.viewModel.save()
        #expect(copied == ["#ad"])
    }

    // MARK: - The v26 review: stage, compare, length

    private func makeVideoScenario(
        numbers: [Int] = [1, 2, 3], current: Int = 2, best: Int? = nil, drafts: FakeDraftStore = FakeDraftStore()
    ) -> (viewModel: TakeReviewViewModel, takes: [Take], defaults: TestDefaults, drafts: FakeDraftStore) {
        let defaults = TestDefaults()
        let script = UUID()
        let all = numbers.map { TestData.take(scriptID: script, number: $0, isBest: $0 == best) }
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: all))
        takes.load()
        let id = all.first { $0.number == current }!.id
        let quota = UsageQuotaService(counter: FakeExportCountStore(), defaults: defaults.defaults)
        let viewModel = TakeReviewViewModel(
            takeID: id, takes: takes, quota: quota, tier: { .free },
            exporter: FakeVideoExporter(), photos: FakePhotoSaver(), sharing: FakeVideoSharing(),
            ledger: ExportLedgerService(store: FakeExportLedgerStore(), quota: quota), editing: FakeTakeEditor(),
            library: ScriptLibraryService(repository: FakeScriptRepository()), rules: TestData.rulesService(),
            profile: CreatorProfileService(defaults: defaults.defaults), preferences: PreferencesService(defaults: defaults.defaults),
            drafts: drafts, toast: ToastService()
        )
        return (viewModel, all, defaults, drafts)
    }

    @Test func theNeighborsAreTheOtherTakesByNumber() {
        let scenario = makeVideoScenario()
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.neighbor(-1)?.number == 1)
        #expect(scenario.viewModel.neighbor(1)?.number == 3)
    }

    @Test func thereIsNoNeighborPastTheEnds() {
        let first = makeVideoScenario(current: 1)
        defer { first.defaults.tearDown() }
        #expect(first.viewModel.neighbor(-1) == nil)
        let last = makeVideoScenario(current: 3)
        defer { last.defaults.tearDown() }
        #expect(last.viewModel.neighbor(1) == nil)
    }

    @Test func aSingleTakeHasNoNeighbor() {
        let scenario = makeVideoScenario(numbers: [1], current: 1)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.neighbor(1) == nil)
    }

    @Test func theStageFollowsTheVideoNotJustTheTake() {
        let scenario = makeVideoScenario()
        defer { scenario.defaults.tearDown() }
        // Three takes and none starred: pick the best.
        #expect(scenario.viewModel.stage == .pick)
        scenario.viewModel.toggleBest()
        #expect(scenario.viewModel.stage == .ready)
        // An edit left open on any take of the video puts it in edit; the main action reads "Continue" on that take only.
        #expect(!scenario.viewModel.hasOpenEdit)
        let other = scenario.takes.first { $0.number == 3 }!
        scenario.drafts.drafts[other.id] = QuickEditDraft(
            takeID: other.id, edit: TakeEdit(sourceDuration: 30, aspect: .portrait), playhead: 0,
            history: EditHistory<EditSnapshot>(), savedAt: TestData.now
        )
        #expect(scenario.viewModel.stage == .edit)
        #expect(!scenario.viewModel.hasOpenEdit, "Edit on this take starts its own: its \"Yes, share\" shares this take")
        let onTheEdit = makeVideoScenario(current: 3)
        defer { onTheEdit.defaults.tearDown() }
        let edited = onTheEdit.takes.first { $0.number == 3 }!
        onTheEdit.drafts.drafts[edited.id] = QuickEditDraft(
            takeID: edited.id, edit: TakeEdit(sourceDuration: 30, aspect: .portrait), playhead: 0,
            history: EditHistory<EditSnapshot>(), savedAt: TestData.now
        )
        #expect(onTheEdit.viewModel.hasOpenEdit)
    }

    @Test func theLengthIsMeasuredAgainstThePlatformsIdealRange() {
        let scenario = makeVideoScenario(numbers: [1], current: 1)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.scriptVersionLabel == "v1")
        let fit = scenario.viewModel.lengthFit
        #expect(fit?.seconds == 30)
        let preset = TestData.rulesService().preset(for: .tiktok, monetizationGoals: CreatorProfile().monetizationGoals)
        #expect(fit?.ideal == preset.idealRange)
    }
}
