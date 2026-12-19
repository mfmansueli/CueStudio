//
//  QuickEditJoinRepeatTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A part that stopped inside a sentence, and the next part that read it again from its start (decision F, 1.0.4): put together, the
/// first part's half sentence is cut at the words heard in it, as its own undo step, so the sentence plays once.
@MainActor
@Suite("Quick edit: a half sentence said twice where two parts meet")
struct QuickEditJoinRepeatTests {
    private let script = ContinuationData.script()

    @MainActor
    private struct Opened {
        let viewModel: QuickEditViewModel
        let files: [URL]

        func cleanUp() {
            for file in files { try? FileManager.default.removeItem(at: file) }
            EditMediaFiles.remove(viewModel.edit.mediaFileNames.union(viewModel.importedFiles))
        }

        /// What plays, in order: each clip's take, and the seconds of it.
        var plays: [(take: UUID?, span: TimeSpan)] {
            viewModel.edit.timeline.segments.map { segment in
                let take = segment.sourceID.map { id in viewModel.edit.sources.first { $0.id == id }?.takeID } ?? viewModel.take.id
                return (take, TimeSpan(start: segment.sourceStart, end: segment.sourceEnd))
            }
        }
    }

    /// Word `index` of the script heard from 0.5 s, 0.4 s apart, each 0.3 s long.
    private func heardWord(_ index: Int, _ text: String) -> CaptionWord {
        CaptionWord(text: text, start: 0.5 + Double(index) * 0.4, end: 0.8 + Double(index) * 0.4)
    }

    private func word(_ phrase: String) -> Int {
        let words = ScriptWords(text: script.text, language: script.language)
        return words.word(at: ContinuationData.place(phrase, in: script))
    }

    /// `first` and `second` put together; the first is heard up to the word it stopped at when `heard`, or only up to the words
    /// `heardUntil` when given.
    private func open(_ first: Take, _ second: Take, heard: Bool = true, heardUntil: String? = nil) async throws -> Opened {
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [first, second]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let files = [first, second].map { takes.videoURL(for: $0) }
        for file in files { try Data("video".utf8).write(to: file) }
        if heard, let reading = first.reading {
            let words = ScriptWords(text: script.text, language: script.language)
            let stopped = heardUntil.map { word($0) } ?? words.word(at: reading.end)
            editor.spoken[files[0]] = words.tokens.prefix(stopped).enumerated().map { heardWord($0.offset, $0.element) }
        }
        let viewModel = QuickEditViewModel(
            take: try #require(takes.takes.first { $0.id == first.id }), takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
            parts: PartsOpening(takes: [first, second], seen: [], cutsLongPauses: false)
        )
        await viewModel.prepare()
        return Opened(viewModel: viewModel, files: files)
    }

    @Test func theHalfSentenceSaidTwiceIsCutOnceAndUndoBringsItBack() async throws {
        // Take 1 stopped after "Eu anoto a minha em um"; take 2 read that sentence again from "Eu anoto".
        let first = ContinuationData.take(1, of: script, until: "caderno azul")
        let second = ContinuationData.take(2, of: script, from: "Eu anoto", until: "Segunda parte")
        let opened = try await open(first, second)
        defer { opened.cleanUp() }
        let plays = opened.plays
        #expect(plays.map(\.take) == [first.id, second.id])
        // The first part ends after the word before "Eu", with half the pause after it: none of "Eu anoto a minha em um" plays twice.
        let lastKept = word("Eu anoto") - 1
        #expect(abs(plays[0].span.end - (0.8 + Double(lastKept) * 0.4 + 0.05)) < 0.000_1)
        #expect(plays[0].span.start == 0)
        #expect(plays[1].span == TimeSpan(start: 0, end: 30), "the part that says the sentence whole plays whole")
        opened.viewModel.undo()
        #expect(opened.plays.map(\.take) == [first.id, second.id], "one Undo brings the half sentence back, not the parts apart")
        #expect(opened.plays[0].span == TimeSpan(start: 0, end: 30))
    }

    @Test func aPartThatStoppedAtASentencesEndPlaysWhole() async throws {
        let first = ContinuationData.take(1, of: script, until: "Segunda parte")
        let second = ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte")
        let opened = try await open(first, second)
        defer { opened.cleanUp() }
        #expect(opened.plays.allSatisfy { $0.span == TimeSpan(start: 0, end: 30) })
    }

    /// Without the words heard in it, where the half sentence starts is a guess: nothing is cut.
    @Test func aPartThatCantBeHeardIsNotCut() async throws {
        let first = ContinuationData.take(1, of: script, until: "caderno azul")
        let second = ContinuationData.take(2, of: script, from: "Eu anoto", until: "Segunda parte")
        let opened = try await open(first, second, heard: false)
        defer { opened.cleanUp() }
        #expect(opened.plays.allSatisfy { $0.span == TimeSpan(start: 0, end: 30) })
    }

    /// Its place says it stopped inside the sentence, but the recognizer heard it only up to an earlier sentence: the words after
    /// that may be said only once, so nothing is cut (the iPhone's lab case 7, 18/12/2026).
    @Test func aPartHeardOnlyUpToAnEarlierSentenceIsNotCut() async throws {
        let first = ContinuationData.take(1, of: script, until: "caderno azul")
        let second = ContinuationData.take(2, of: script, from: "Eu anoto", until: "Segunda parte")
        let opened = try await open(first, second, heardUntil: "daquelas que")
        defer { opened.cleanUp() }
        #expect(opened.plays.allSatisfy { $0.span == TimeSpan(start: 0, end: 30) })
        #expect(!opened.viewModel.canUndo, "no undo step when nothing is cut")
    }

    @Test func aClipTheCreatorCutShorterStaysAsItIs() throws {
        let take = TestData.take(scriptID: script.id)
        var edit = TakeEdit(sourceDuration: 30, aspect: take.aspect)
        let clip = try #require(edit.timeline.segments.first)
        let trimmed = edit.timeline.trimSegment(id: clip.id, edge: .end, toSource: 10)
        #expect(trimmed)
        let pastItsEnd = QuickEditViewModel.cutRepeat(of: nil, at: 12, in: &edit)
        #expect(!pastItsEnd && edit.timeline.segments.first?.sourceEnd == 10)
        let inside = QuickEditViewModel.cutRepeat(of: nil, at: 8, in: &edit)
        #expect(inside && edit.timeline.segments.first?.sourceEnd == 8)
        let aBreath = QuickEditViewModel.cutRepeat(of: nil, at: 7.9, in: &edit)
        #expect(!aBreath, "a breath past the cut isn't words said twice")
    }
}
