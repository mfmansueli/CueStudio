//
//  PrompterSilentTakeTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A take that read none of the script (Voice in a silent room, words the recognizer missed, a text that never moved) is no part: it opens
/// its review like a take without a script, wherever in the video it started; a take that read something and stopped inside the script is
/// still a part and keeps the camera, its card saying it is in (QA 18/12/2026: three minutes recorded ended on the camera with no word).
@MainActor
@Suite("Prompter silent take")
struct PrompterSilentTakeTests {
    private let script = ContinuationData.script()

    @Test(arguments: [ScrollMode.voice, .steady])
    func aTakeThatReadNothingOpensItsReview(_ mode: ScrollMode) async {
        let recorder = ContinuationRecorder(script: script, scrollMode: mode)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        // Nobody speaks (Voice); the text is paused all along (Steady).
        if mode == .steady { viewModel.pause() }
        await viewModel.stopRecording()
        #expect(!viewModel.isRecording)
        #expect(viewModel.reviewingTake?.number == 1, "a take that read nothing opens its review")
        #expect(viewModel.partsNote == nil)
        await viewModel.disappear()
    }

    /// After a part, a take that reads nothing from where the next part starts: its review, not the camera; ‹ comes back to the camera with
    /// the text still where the next part starts.
    @Test func aSilentTakeAfterAPartOpensItsReview() async {
        let recorder = ContinuationRecorder(script: script)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        recorder.layOut(viewModel)
        #expect(viewModel.reviewingTake == nil && viewModel.partsNote == .partIn(1), "a part that read something keeps the camera")

        await viewModel.recordButtonTapped()
        await viewModel.stopRecording()
        #expect(viewModel.reviewingTake?.number == 2, "the silent take opens its review")
        await viewModel.recordNextTake()
        recorder.layOut(viewModel)
        #expect(recorder.words(at: viewModel.layoutAnchor?.place) == "segunda parte o", "the next part still starts after the first")
        await viewModel.disappear()
    }
}
