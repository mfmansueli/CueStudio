//
//  QuickEditPartPiecesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A take that jumped over a stretch, and the stretch recorded later (`TakeParts.Part.spoken`, `PartPieceTimes`): the editor cuts the take
/// into its pieces at the words heard in it, so the stretch plays once, between them.
@MainActor
@Suite("Quick edit: a take in pieces")
struct QuickEditPartPiecesTests {
    private let script = TestData.script(text: "One two three. Four five six. Seven eight nine.")

    @MainActor
    private struct Opened {
        let viewModel: QuickEditViewModel
        let jumped: Take
        let stretch: Take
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

    /// The take that jumped (first and last sentences) and the middle one recorded later; `heard`: whether its words can be heard;
    /// `jumps`: false for a whole take whose middle the later one redid (decision F), which read the middle too.
    private func open(heard: Bool, pieces: Bool = true, jumps: Bool = true) async throws -> Opened {
        var jumped = TestData.take(scriptID: script.id, number: 1)
        jumped.scriptReference = script
        let words = ScriptWords(text: script.text, language: script.language)
        jumped.reading = TakeReading(
            start: .top, end: words.place(ofWord: 9), followedVoice: true,
            skipped: jumps ? [TakeReading.Skip(from: words.place(ofWord: 3), to: words.place(ofWord: 6))] : nil
        )
        let stretch = TestData.take(scriptID: script.id, number: 2)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [jumped, stretch]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let files = [jumped, stretch].map { takes.videoURL(for: $0) }
        for file in files { try Data("video".utf8).write(to: file) }
        if heard {
            editor.spoken[files[0]] = [
                CaptionWord(text: "One", start: 0.5, end: 0.8), CaptionWord(text: "two", start: 0.9, end: 1.2),
                CaptionWord(text: "three.", start: 1.3, end: 1.6), CaptionWord(text: "Seven", start: 4, end: 4.3),
                CaptionWord(text: "eight", start: 4.4, end: 4.7), CaptionWord(text: "nine.", start: 4.8, end: 5.1),
            ]
        }
        let opening = PartsOpening(
            takes: [jumped, stretch, jumped], seen: [], cutsLongPauses: false, pieces: pieces ? [0..<3, nil, 6..<9] : []
        )
        let viewModel = QuickEditViewModel(
            take: try #require(takes.takes.first { $0.id == jumped.id }), takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(), parts: opening
        )
        await viewModel.prepare()
        return Opened(viewModel: viewModel, jumped: jumped, stretch: stretch, files: files)
    }

    /// The first test of every stage: parts that are whole takes play whole, as before.
    @Test func wholeTakesPlayWhole() async throws {
        let opened = try await open(heard: true, pieces: false)
        defer { opened.cleanUp() }
        #expect(opened.plays.allSatisfy { $0.span.start == 0 && $0.span.end == 30 })
    }

    @Test func theStretchRecordedLaterPlaysOnceBetweenThePieces() async throws {
        let opened = try await open(heard: true)
        defer { opened.cleanUp() }
        let plays = opened.plays
        #expect(plays.map(\.take) == [opened.jumped.id, opened.stretch.id, opened.jumped.id])
        #expect(abs(plays[0].span.start - 0.2) < 0.000_1 && abs(plays[0].span.end - 1.9) < 0.000_1)
        #expect(plays[1].span == TimeSpan(start: 0, end: 30))
        #expect(abs(plays[2].span.start - 3.7) < 0.000_1 && abs(plays[2].span.end - 5.4) < 0.000_1)
        // Nothing of the take between its pieces (where the jump was) plays.
        #expect(!plays.contains { $0.take == opened.jumped.id && $0.span.overlaps(TimeSpan(start: 2, end: 3.6)) })
        #expect(opened.viewModel.edit.partsSeen == [opened.stretch.id])
    }

    /// A take that can't be heard is shared by words: still cut, still once.
    @Test func aTakeNotHeardIsSharedByWords() async throws {
        let opened = try await open(heard: false)
        defer { opened.cleanUp() }
        let plays = opened.plays
        #expect(plays.map(\.take) == [opened.jumped.id, opened.stretch.id, opened.jumped.id])
        #expect(plays[0].span == TimeSpan(start: 0, end: 15))
        #expect(plays[2].span == TimeSpan(start: 15, end: 30))
    }

    /// QA 19/12/2026 (video 7): a whole take whose middle was recorded again, and that can't be heard, read the middle too. Shared over
    /// its pieces only, the middle's seconds went into both pieces and played again around the take that redid it.
    @Test func aWholeTakeNotHeardKeepsItsMiddleOut() async throws {
        let opened = try await open(heard: false, jumps: false)
        defer { opened.cleanUp() }
        let plays = opened.plays
        #expect(plays.map(\.take) == [opened.jumped.id, opened.stretch.id, opened.jumped.id])
        #expect(plays[0].span == TimeSpan(start: 0, end: 10))
        #expect(plays[2].span == TimeSpan(start: 20, end: 30))
    }
}
