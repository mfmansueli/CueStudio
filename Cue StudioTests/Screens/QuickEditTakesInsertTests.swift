//
//  QuickEditTakesInsertTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Several takes brought into the editor at once: their files linked, one undo step, one that fails left out.
@MainActor
@Suite("Quick edit: several takes put in at once")
struct QuickEditTakesInsertTests {
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let editor: FakeTakeEditor
        let others: [Take]
        let files: [URL]

        @MainActor
        func cleanUp() {
            for file in files { try? FileManager.default.removeItem(at: file) }
            EditMediaFiles.remove(viewModel.edit.mediaFileNames.union(viewModel.importedFiles))
        }
    }

    /// A take open in the editor and three others of its script, 10, 11 and 12 s long.
    private func makeScenario() async throws -> Scenario {
        let script = TestData.script(text: "Okay, real talk.")
        let take = TestData.take(scriptID: script.id, number: 1)
        let others = (2...4).map { TestData.take(scriptID: script.id, number: $0) }
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take] + others))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let editor = FakeTakeEditor()
        let viewModel = QuickEditViewModel(
            take: try #require(takes.takes.first { $0.id == take.id }), takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        let files = others.map { takes.videoURL(for: $0) }
        for (index, file) in files.enumerated() {
            try Data("video".utf8).write(to: file)
            editor.durations[file] = TimeInterval(10 + index)
        }
        return Scenario(viewModel: viewModel, editor: editor, others: others, files: files)
    }

    private func titles(_ viewModel: QuickEditViewModel) -> [String] {
        viewModel.edit.timeline.segments.map { segment in
            viewModel.edit.sources.first { $0.id == segment.sourceID }?.title ?? "take"
        }
    }

    @Test func theyGoInTogetherInOrderAndLeaveTogether() async throws {
        let scenario = try await makeScenario()
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        let before = viewModel.snapshot
        let steps = viewModel.document.history.past.count
        let brought = await viewModel.clips.bring(scenario.others)
        #expect(brought.failures.isEmpty)
        // Brought in, not in the edit yet.
        #expect(viewModel.snapshot == before)
        let ids = viewModel.clips.insert(brought.clips)
        #expect(ids.compactMap(\.self).count == 3)
        #expect(titles(viewModel) == ["take", "Test script · Take 2", "Test script · Take 3", "Test script · Take 4"])
        #expect(viewModel.edit.sources.map(\.duration) == [10, 11, 12])
        #expect(viewModel.edit.sources.map(\.takeID) == scenario.others.map(\.id))
        #expect(viewModel.edit.sources.allSatisfy { $0.scriptReference?.text == "Okay, real talk." && EditMediaFiles.exists($0.fileName) })
        #expect(viewModel.document.history.past.count == steps + 1)
        viewModel.undo()
        #expect(viewModel.snapshot == before)
        viewModel.redo()
        #expect(titles(viewModel).count == 4)
    }

    @Test func oneWhoseFileIsGoneDoesNotStopTheOthers() async throws {
        let scenario = try await makeScenario()
        defer { scenario.cleanUp() }
        scenario.editor.missing = [scenario.files[1]]
        let brought = await scenario.viewModel.clips.bring(scenario.others)
        #expect(brought.failures.map(\.take.id) == [scenario.others[1].id])
        #expect(brought.clips.map(\.source.takeID) == [scenario.others[0].id, scenario.others[2].id])
        scenario.viewModel.clips.insert(brought.clips)
        #expect(titles(scenario.viewModel) == ["take", "Test script · Take 2", "Test script · Take 4"])
    }

    /// The length reads, but the file can't be brought in.
    @Test func oneThatCannotBeLinkedIsAFailureToo() async throws {
        let scenario = try await makeScenario()
        defer { scenario.cleanUp() }
        try FileManager.default.removeItem(at: scenario.files[0])
        let brought = await scenario.viewModel.clips.bring(scenario.others)
        #expect(brought.failures.map(\.take.id) == [scenario.others[0].id])
        #expect(brought.clips.count == 2)
        #expect(scenario.viewModel.importedFiles.count == 2)
    }

    @Test func nothingPutInIsNoUndoStep() async throws {
        let scenario = try await makeScenario()
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        let steps = viewModel.document.history.past.count
        for file in scenario.files { scenario.editor.durations[file] = 0.01 }
        let brought = await viewModel.clips.bring(scenario.others)
        #expect(viewModel.clips.insert(brought.clips) == [nil, nil, nil])
        #expect(viewModel.clips.insert([]).isEmpty)
        #expect(viewModel.document.history.past.count == steps)
        #expect(!viewModel.hasUnsavedChanges)
    }

    @Test func closedMeanwhileNothingIsBroughtIn() async throws {
        let scenario = try await makeScenario()
        defer { scenario.cleanUp() }
        let viewModel = scenario.viewModel
        scenario.editor.whileReadingLength = { if !viewModel.isClosed { viewModel.cancel() } }
        let brought = await viewModel.clips.bring(scenario.others)
        #expect(viewModel.isClosed)
        #expect(brought.clips.isEmpty && brought.failures.isEmpty)
        #expect(viewModel.importedFiles.isEmpty)
        await viewModel.clips.addClip(from: scenario.others[0])
        #expect(viewModel.edit.sources.isEmpty)
    }

    /// Left without keeping them, the files brought in go too; the takes' own recordings stay.
    @Test func leavingWithoutThemRemovesTheirFiles() async throws {
        let scenario = try await makeScenario()
        defer { scenario.cleanUp() }
        let brought = await scenario.viewModel.clips.bring(scenario.others)
        let names = brought.clips.map(\.source.fileName)
        #expect(names.allSatisfy { EditMediaFiles.exists($0) })
        scenario.viewModel.cancel()
        #expect(!names.contains { EditMediaFiles.exists($0) })
        #expect(scenario.files.allSatisfy { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) })
    }
}
