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

    /// Save take on a part apart (decision A): the recording goes to Photos, and nothing else changes: not shared, no free export spent,
    /// no "Ready to travel", so the camera and the parts' reminder stay.
    @Test func savingAPartKeepsTheCameraAndTheReminder() async throws {
        let all = parts()
        let scenario = review(all)
        defer { scenario.defaults.tearDown() }
        let photos = try #require(scenario.viewModel.photos as? FakePhotoSaver)
        let left = scenario.viewModel.exportsLeft
        await scenario.viewModel.saveTake()
        #expect(photos.savedURLs == [scenario.viewModel.takes.videoURL(for: all[0])])
        #expect(scenario.viewModel.savesToPhotos == 1)
        #expect(scenario.viewModel.takes.take(id: all[0].id)?.isExported == false)
        #expect(scenario.viewModel.exportsLeft == left)
        #expect(scenario.viewModel.celebration == nil && scenario.viewModel.runningAction == nil)
    }

    @Test func savingAPartWithoutPhotosShowsTheCard() async throws {
        let scenario = review(parts())
        defer { scenario.defaults.tearDown() }
        let photos = try #require(scenario.viewModel.photos as? FakePhotoSaver)
        photos.error = PhotoLibraryError.notAuthorized
        await scenario.viewModel.saveTake()
        #expect(scenario.viewModel.photosDenied)
        #expect(scenario.viewModel.savesToPhotos == 0)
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
