//
//  PrompterPartAtTheEndTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A part that reads on to the script's end in Steady: what it is when it stops there, and when ▶ starts the text over before Stop. The
/// second is what the language walk of 19/12/2026 met once in about 70 runs (Vietnamese): its Pause came after the text had stopped at its
/// end, so it was ▶.
@MainActor
@Suite("Prompter part at the end")
struct PrompterPartAtTheEndTests {
    private let script = ContinuationData.script()

    /// Part 1 from the top to "Segunda parte", Next part from its review (as from Takes), and part 2 recorded until the text stops at the
    /// script's end.
    private func recordPartTwoToTheEnd(_ recorder: ContinuationRecorder) async -> PrompterViewModel {
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        recorder.scroll(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        #expect(viewModel.reviewingTake == nil, "part 1 keeps the camera")
        viewModel.openLastTake()
        await viewModel.recordNextTake()
        recorder.layOut(viewModel)
        #expect(recorder.words(at: viewModel.layoutAnchor?.place) == "segunda parte o")
        await viewModel.recordButtonTapped()
        recorder.scroll(viewModel, until: nil)
        viewModel.recordingSeconds += 1
        #expect(!viewModel.isPlaying && viewModel.engine.isAtEnd, "the text stops at its end by itself")
        return viewModel
    }

    /// Stop, as the red button does it: past the warning that the video is short of its length goal.
    private func stop(_ viewModel: PrompterViewModel) async {
        await viewModel.recordButtonTapped()
        if viewModel.showsStopWarning { await viewModel.stopAnyway() }
    }

    @Test func stoppedAtTheEndItIsTheLastPart() async throws {
        let recorder = ContinuationRecorder(script: script, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recordPartTwoToTheEnd(recorder)
        await stop(viewModel)
        let second = try #require(recorder.takes.takes.first { $0.number == 2 })
        let reading = try #require(second.reading)
        #expect(recorder.words(at: reading.start) == "segunda parte o")
        #expect(viewModel.reviewingTake?.number == 2, "read to the end: its review opens")
        #expect(recorder.takes.parts(of: second, script: script).parts.map(\.take.number) == [1, 2])
        #expect(!viewModel.reviewStartsWithPick, "parts aren't versions to choose from")
        await viewModel.disappear()
    }

    /// ▶ once the text stopped at its end starts it over from the top ("read to its end, it starts over"), and one recording covers from
    /// the earliest word it read to the furthest: a whole take, not Part 2 is in. Its review opens on Pick your best take, the part before
    /// it now a try of it.
    @Test func playAtTheEndStartsOverAndTheTakeIsWhole() async throws {
        let recorder = ContinuationRecorder(script: script, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recordPartTwoToTheEnd(recorder)
        // The compact bar's ▶ (the walk's Pause, tapped a moment too late).
        viewModel.togglePlay()
        #expect(viewModel.isPlaying && viewModel.engine.offset == 0, "it starts over from the top")
        recorder.run(viewModel, for: 1)
        viewModel.recordingSeconds += 1
        await stop(viewModel)
        let second = try #require(recorder.takes.takes.first { $0.number == 2 })
        let reading = try #require(second.reading)
        #expect(viewModel.scriptWords.word(at: reading.start) == 0, "it covers the top it went back to")
        #expect(viewModel.reviewingTake?.number == 2, "a whole take: its review opens")
        #expect(!recorder.takes.parts(of: second, script: script).isInParts, "the part is a try of the whole take")
        #expect(viewModel.reviewStartsWithPick)
        await viewModel.disappear()
    }
}
