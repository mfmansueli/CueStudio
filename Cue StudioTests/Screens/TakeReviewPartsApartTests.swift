//
//  TakeReviewPartsApartTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The review of a video recorded in parts: Share waits until the parts are put together (it says so, and the editor opens), and the trash
/// on the take holding the edit hands the edit on.
@MainActor
@Suite("TakeReview parts apart")
struct TakeReviewPartsApartTests {
    private let script = ContinuationData.script()

    private func review(
        _ all: [Take], drafts: FakeDraftStore = FakeDraftStore()
    ) -> (viewModel: TakeReviewViewModel, toast: ToastService, defaults: TestDefaults) {
        let defaults = TestDefaults()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: all), drafts: drafts)
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let toast = ToastService()
        let quota = UsageQuotaService(counter: FakeExportCountStore(), defaults: defaults.defaults)
        let viewModel = TakeReviewViewModel(
            takeID: all[0].id, takes: takes, quota: quota, tier: { .free },
            exporter: FakeVideoExporter(), photos: FakePhotoSaver(), sharing: FakeVideoSharing(),
            ledger: ExportLedgerService(store: FakeExportLedgerStore(), quota: quota), editing: FakeTakeEditor(),
            library: library, rules: TestData.rulesService(), profile: CreatorProfileService(defaults: defaults.defaults),
            preferences: PreferencesService(defaults: defaults.defaults), drafts: drafts, toast: toast
        )
        return (viewModel, toast, defaults)
    }

    private func parts() -> [Take] {
        [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: nil),
        ]
    }

    /// The first test of every stage: whole takes share as they always did.
    @Test func wholeTakesShareAsBefore() {
        let scenario = review([ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: nil)])
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.partsToPutTogether() == nil)
        #expect(scenario.toast.message == nil)
    }

    @Test func partsApartSayToPutThemTogetherFirst() {
        let all = parts()
        let scenario = review(all)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.partsToPutTogether()?.id == all[0].id)
        #expect(scenario.toast.message == "Put your parts together first")
    }

    @Test func onceAnEditHoldsThemShareGoesAhead() {
        var all = parts()
        all[1].isEdited = true
        let scenario = review(all)
        defer { scenario.defaults.tearDown() }
        #expect(!scenario.viewModel.arePartsApart)
        #expect(scenario.viewModel.partsToPutTogether() == nil)
    }

    /// A draft of the first part edited alone, before the second was recorded, doesn't hold the parts: Edit still opens Before you
    /// edit (so Share, which asks to put them together first, doesn't send the creator round in a circle). Once a draft holds them,
    /// Edit goes back to it.
    @Test func aLoneDraftStillOpensBeforeYouEdit() throws {
        let all = parts()
        let drafts = FakeDraftStore()
        let lone = TakeEdit(sourceDuration: all[0].duration, aspect: all[0].aspect)
        try drafts.save(QuickEditDraft(takeID: all[0].id, edit: lone, playhead: 0, history: EditHistory(), savedAt: .now))
        let scenario = review(all, drafts: drafts)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.partsToPutTogether()?.id == all[0].id)
        guard case .beforeYouEdit = scenario.viewModel.editEntry(for: all[1]) else {
            Issue.record("A lone draft skipped Before you edit")
            return
        }
        var together = lone
        together.partsSeen = [all[1].id]
        try drafts.save(QuickEditDraft(takeID: all[0].id, edit: together, playhead: 0, history: EditHistory(), savedAt: .now))
        guard case .together(let open) = scenario.viewModel.editEntry(for: all[1]) else {
            Issue.record("A draft holding the parts wasn't opened")
            return
        }
        #expect(open.id == all[0].id)
    }

    /// The review's trash on the take holding the edit: the other part keeps it.
    @Test func deletingTheTakeHoldingTheEditHandsItOn() throws {
        var all = parts()
        all[0].edit = TakeEdit(sourceDuration: all[0].duration, aspect: all[0].aspect)
        all[0].isEdited = true
        let video = URL.temporaryDirectory.appending(path: all[0].fileName)
        try Data([0]).write(to: video)
        defer { try? FileManager.default.removeItem(at: video) }
        let scenario = review(all)
        defer { scenario.defaults.tearDown() }
        let next = scenario.viewModel.delete()
        #expect(next?.id == all[1].id)
        let heir = try #require(scenario.viewModel.takes.take(id: all[1].id))
        #expect(heir.isEdited && heir.edit?.sources.first?.takeID == all[0].id)
        heir.edit?.sources.first.map { EditMediaFiles.remove([$0.fileName]) }
    }
}
