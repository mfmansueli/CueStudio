//
//  QuickEditNewPartsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video whose parts were put together, opened again after another part was recorded: it goes in at its place, as one undo step; a
/// part the creator took out never comes back.
@MainActor
@Suite("Quick edit: a part recorded later")
struct QuickEditNewPartsTests {
    private let script = ContinuationData.script()

    /// The four parts of the script, one take each.
    private func parts() -> [Take] {
        [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Terceira parte", until: "Última parte"),
            ContinuationData.take(4, of: script, from: "Última parte", until: nil),
        ]
    }

    /// Parts one, two and four put together and saved on Take 1; then Take 3 is in the library and the editor opens again.
    private func reopened(
        tookOutPartTwo: Bool = false
    ) async throws -> (viewModel: QuickEditViewModel, takes: TakeLibraryService, parts: [Take], files: [URL]) {
        let parts = parts()
        let repository = FakeTakeRepository(takes: [parts[0], parts[1], parts[3]])
        let takes = TakeLibraryService(repository: repository)
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let files = parts.map { takes.videoURL(for: $0) }
        for file in files { try Data("video".utf8).write(to: file) }
        func open(_ opening: PartsOpening?) async throws -> QuickEditViewModel {
            let viewModel = QuickEditViewModel(
                take: try #require(takes.take(id: parts[0].id)), takes: takes, library: library, editing: editor,
                drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
                mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(), parts: opening
            )
            await viewModel.prepare()
            return viewModel
        }
        let first = try await open(PartsOpening(takes: [parts[0], parts[1], parts[3]], seen: [], cutsLongPauses: false))
        if tookOutPartTwo, let second = first.edit.timeline.segments.dropFirst().first { first.clips.deleteClip(second.id) }
        #expect(first.done() == true)
        repository.takes.append(parts[2])
        takes.load()
        return (try await open(nil), takes, parts, files)
    }

    private func order(_ viewModel: QuickEditViewModel) -> [Int] {
        viewModel.edit.timeline.segments.compactMap { segment in
            let id = segment.sourceID.map { source in viewModel.edit.sources.first { $0.id == source }?.takeID } ?? viewModel.take.id
            return parts().firstIndex { $0.id == id }.map { $0 + 1 }
        }
    }

    @Test func aPartRecordedLaterGoesInAtItsPlaceAsOneStep() async throws {
        let opened = try await reopened()
        defer { opened.files.forEach { try? FileManager.default.removeItem(at: $0) } }
        #expect(order(opened.viewModel) == [1, 2, 3, 4])
        #expect(opened.viewModel.toast.message == "New part added, in the script's order")
        #expect(opened.viewModel.canUndo)
        opened.viewModel.undo()
        #expect(order(opened.viewModel) == [1, 2, 4])
    }

    @Test func aPartTakenOutNeverComesBack() async throws {
        let opened = try await reopened(tookOutPartTwo: true)
        defer { opened.files.forEach { try? FileManager.default.removeItem(at: $0) } }
        #expect(order(opened.viewModel) == [1, 3, 4])
    }
}
