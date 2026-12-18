//
//  QuickEditJoinsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The export's cuts decided while the creator edits (`QuickEditViewModel+Joins`, `JoinPreparation`): once the edit settles, and again
/// after a change, so Save and Share only draw.
@MainActor
@Suite("Quick edit: cuts decided ahead")
struct QuickEditJoinsTests {
    @Test func theCutsAreDecidedOnceTheEditSettlesAndAgainAfterAChange() async throws {
        let take = TestData.take(scriptID: UUID(), number: 1)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 20
        let file = takes.videoURL(for: take)
        try Data("video".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let viewModel = QuickEditViewModel(
            take: try #require(takes.takes.first), takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        // Opened: decided once it has settled, for the edit as it is.
        await Wait.until { editor.preparedJoins.last == viewModel.edit }
        let opened = editor.preparedJoins.count
        // A pause cut out moves the cuts: they are decided again, once, for the edit as it now is.
        viewModel.document.changeEdit { _ = $0.timeline.remove([TimeSpan(start: 5, end: 6)]) }
        viewModel.document.changeEdit { _ = $0.timeline.remove([TimeSpan(start: 9, end: 10)]) }
        await Wait.until { editor.preparedJoins.count > opened }
        #expect(editor.preparedJoins.last == viewModel.edit)
        #expect(editor.preparedJoins.count == opened + 1, "two changes in a row are decided once")
    }
}
