//
//  QuickEditBrollPartTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Picking the part of a video laid over the take, apart from where it shows.
@MainActor
@Suite("Quick edit B-roll part")
struct QuickEditBrollPartTests {
    @Test func slippingKeepsItsPlaceAndLengthStaysInsideTheFile() async throws {
        var take = TestData.take(scriptID: nil, number: 3)
        take.duration = 30
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let player = FakeEditPlayback()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor, drafts: FakeDraftStore(), toast: ToastService(),
            player: player, mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        player.currentTime = 5
        viewModel.overlays.addMedia(ImportedMedia(kind: .video, fileName: "v-\(UUID().uuidString).mov", aspect: 1, duration: 8))
        let id = try #require(viewModel.edit.media.first?.id)
        viewModel.overlays.setMediaLength(id, 3)
        let place = viewModel.mediaBars.first { $0.id == id }?.span
        #expect(place?.duration == 3)
        viewModel.overlays.slipMedia(id, toStart: 4)
        #expect(viewModel.edit.media.first?.startInFile == 4)
        #expect(viewModel.mediaBars.first { $0.id == id }?.span == place)
        // 8 s of video, 3 s shown: it can start at 5 at most.
        viewModel.overlays.slipMedia(id, toStart: 7)
        #expect(viewModel.edit.media.first?.startInFile == 5)
        // From 5 s there are 3 s left: it can't play longer.
        viewModel.overlays.setMediaLength(id, 6)
        #expect(viewModel.mediaBars.first { $0.id == id }?.span.duration == 3)
        viewModel.undo()
        #expect(viewModel.edit.media.first?.startInFile == 4)
    }
}
