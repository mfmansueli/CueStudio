//
//  PrompterLayoutSettlingTests.swift
//  Cue StudioTests
//

import Foundation
import Observation
import Testing
@testable import Cue_Studio

/// The text put back at its word must settle: the layout reports its measures again and again (the 17/12/2026 freeze: the main thread at 100%
/// for 90 s, laying out the recorder over and over while the text waited inside the script).
@MainActor
@Suite("Prompter layout settling")
struct PrompterLayoutSettlingTests {
    private let script = ContinuationData.script()

    private func waitingRecorder() async -> (ContinuationRecorder, PrompterViewModel) {
        let recorder = ContinuationRecorder(script: script, takes: [
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ], scrollMode: .voice)
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        return (recorder, viewModel)
    }

    /// Whether `change` told anything that watches the text's scroll.
    private func movesTheText(_ viewModel: PrompterViewModel, _ change: () -> Void) -> Bool {
        let told = Told()
        withObservationTracking { _ = viewModel.engine } onChange: { told.value = true }
        change()
        return told.value
    }

    /// What the observation's change handler saw (it may run on any thread; here it runs inside `change`, on this one).
    private nonisolated final class Told: @unchecked Sendable {
        var value = false
    }

    @Test func theSameMeasuresAgainChangeNothing() async {
        let (recorder, viewModel) = await waitingRecorder()
        defer { recorder.tearDown() }
        #expect(viewModel.placedText == .continues && viewModel.layoutAnchor != nil)
        let frames = viewModel.paragraphFrames
        let height = viewModel.engine.contentHeight
        let moved = movesTheText(viewModel) {
            for (index, frame) in frames.enumerated() { viewModel.updateParagraphFrame(frame, at: index) }
            viewModel.updateLayout(contentHeight: height)
        }
        #expect(!moved, "a report that changes nothing redraws the text, and the layout runs again")
        await viewModel.disappear()
    }

    /// Two layouts that keep answering each other: the text is put back a bounded number of times, then stays where it is.
    @Test func layoutsThatAnswerEachOtherSettle() async throws {
        let (recorder, viewModel) = await waitingRecorder()
        defer { recorder.tearDown() }
        let anchor = try #require(viewModel.layoutAnchor)
        // The paragraph the word is in, measured one line lower every other report.
        let paragraph = anchor.words.locations[anchor.word].paragraph
        let first = viewModel.paragraphFrames[paragraph]
        let lower = (first.lowerBound + viewModel.lineHeight)..<(first.upperBound + viewModel.lineHeight)
        var seeks = 0
        for turn in 0..<1_000 {
            let before = viewModel.engine.offset
            viewModel.updateParagraphFrame(turn.isMultiple(of: 2) ? lower : first, at: paragraph)
            if viewModel.engine.offset != before { seeks += 1 }
        }
        #expect(seeks <= LayoutAnchor.seekBudget + 1)
        #expect(viewModel.layoutAnchor == nil, "the word is let go")
        #expect(viewModel.placedText == .continues, "the line over the controls still says where the text is")
        await viewModel.disappear()
    }

    /// A text that plays is never pulled back to where it was put.
    @Test func aPlayingTextIsntPulledBack() async throws {
        let (recorder, viewModel) = await waitingRecorder()
        defer { recorder.tearDown() }
        let paragraph = try #require(viewModel.layoutAnchor).words.locations[viewModel.layoutAnchor?.word ?? 0].paragraph
        let first = viewModel.paragraphFrames[paragraph]
        viewModel.play()
        #expect(viewModel.isPlaying)
        let before = viewModel.engine.offset
        viewModel.updateParagraphFrame((first.lowerBound + viewModel.lineHeight)..<(first.upperBound + viewModel.lineHeight), at: paragraph)
        #expect(viewModel.engine.offset == before)
        viewModel.pause()
        await viewModel.disappear()
    }
}
