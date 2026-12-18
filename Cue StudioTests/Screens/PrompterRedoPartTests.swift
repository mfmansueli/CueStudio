//
//  PrompterRedoPartTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Redo this part on the camera, stopped earlier than the first try: the redo is the part and the text waits where it stopped (18/12/2026,
/// on the iPhone 15 Pro the longer first try played and the text waited after it, while the card said "Part 2 redone").
@MainActor
@Suite("Prompter redo part")
struct PrompterRedoPartTests {
    @Test func aShorterRedoIsThePartAndTheTextWaitsWhereItStopped() async throws {
        let script = ContinuationData.script()
        let first = ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte")
        let recorder = ContinuationRecorder(
            script: script, takes: [first, ContinuationData.take(1, of: script, until: "Segunda parte")], scrollMode: .voice
        )
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.redoThisPart()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, from: "Segunda parte", until: "O fundo verde")
        await viewModel.stopRecording()
        let redo = try #require(recorder.takes.takes.first)
        #expect(redo.part?.redoes == first.id)
        await viewModel.recordNextTake()
        recorder.layOut(viewModel)
        #expect(viewModel.partsNote == .redone(2))
        #expect(recorder.words(at: viewModel.layoutAnchor?.place) == "o fundo verde")
        let video = recorder.takes.parts(of: redo, script: script)
        #expect(video.parts.map(\.take.id).last == redo.id && video.parts.last?.tries.map(\.id) == [first.id])
        await viewModel.disappear()
    }
}
