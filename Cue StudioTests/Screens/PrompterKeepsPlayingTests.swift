//
//  PrompterKeepsPlayingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Only Pause pauses, and the finger wins (owner, 17/12/2026): ⤒ and a finger moving the text keep the play state; while the finger is on
/// the text nothing else moves it; on release Voice waits for the voice from the word on the guide and Steady goes on after a beat.
@MainActor
@Suite("Prompter keeps playing")
struct PrompterKeepsPlayingTests {
    // MARK: - Back to the top

    @Test func backToTheTopWhilePlayingGoesOnPlayingInSteady() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.play()
        recorder.run(viewModel, for: 2)
        #expect(viewModel.engine.offset > 0)
        viewModel.rewind()
        #expect(viewModel.isPlaying && viewModel.engine.offset == 0)
        // A beat to find the first line, then it scrolls on by itself.
        recorder.run(viewModel, for: 0.5)
        #expect(viewModel.engine.offset == 0)
        recorder.run(viewModel, for: 1.5)
        #expect(viewModel.engine.offset > 0)
        await viewModel.disappear()
    }

    @Test func backToTheTopWhilePausedStaysPaused() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.play()
        recorder.run(viewModel, for: 2)
        viewModel.pause()
        viewModel.rewind()
        recorder.run(viewModel, for: 2)
        #expect(!viewModel.isPlaying && viewModel.engine.offset == 0)
        await viewModel.disappear()
    }

    /// The owner's case: recording with Voice Following, ⤒ to try the opening again. It still listens: the next words move the text.
    @Test func backToTheTopMidTakeKeepsFollowingTheVoice() async {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        #expect(viewModel.isRecording && viewModel.isPlaying)
        await recorder.read(viewModel, until: "Segunda parte")
        #expect(viewModel.engine.offset > 0)
        viewModel.rewind()
        #expect(viewModel.isPlaying && viewModel.engine.offset == 0 && !viewModel.heardFirstWord)
        // Nothing said: it waits at the top.
        recorder.run(viewModel, for: 2)
        #expect(viewModel.engine.offset == 0)
        await recorder.read(viewModel, until: "Segunda parte")
        #expect(viewModel.engine.offset > 0)
        await viewModel.stopRecording(openReview: false)
        await viewModel.disappear()
    }

    // MARK: - The finger

    @Test func theFingerWinsInSteadyAndItGoesOnAfterABeat() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.play()
        recorder.run(viewModel, for: 1)
        viewModel.drag(by: -3 * viewModel.lineHeight)
        let left = viewModel.engine.offset
        // The finger rests on the text: nothing scrolls under it.
        recorder.run(viewModel, for: 2)
        #expect(viewModel.engine.offset == left)
        viewModel.dragEnded()
        #expect(viewModel.isPlaying)
        recorder.run(viewModel, for: 0.5)
        #expect(viewModel.engine.offset == left)
        recorder.run(viewModel, for: 1.5)
        #expect(viewModel.engine.offset > left)
        await viewModel.disappear()
    }

    /// Mid-take with Voice Following: words heard while the finger moves the text don't pull it back; let go, it waits for the voice from
    /// the word on the guide.
    @Test func theFingerWinsOverTheVoiceMidTake() async {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        viewModel.drag(by: -4 * viewModel.lineHeight)
        let left = viewModel.engine.offset
        // The creator goes on talking while the finger is down: whatever is heard, the finger wins.
        let opening = (viewModel.script?.text ?? "").split(separator: " ").prefix(8).joined(separator: " ")
        recorder.speech.say(opening)
        for _ in 0..<50 { await Task.yield() }
        recorder.run(viewModel, for: 1)
        #expect(viewModel.engine.offset == left)
        viewModel.dragEnded()
        #expect(viewModel.isPlaying && !viewModel.heardFirstWord)
        recorder.run(viewModel, for: 2)
        #expect(viewModel.engine.offset == left)
        await viewModel.stopRecording(openReview: false)
        await viewModel.disappear()
    }

    /// A drag the system takes away (Notification Center, a call) never ends: Pause then ▶, or the next take, still moves the text.
    @Test func aDragThatNeverEndsHoldsTheTextOnlyUntilPlayOrTheNextTake() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.play()
        viewModel.drag(by: -2 * viewModel.lineHeight)
        viewModel.pause()
        viewModel.play()
        let left = viewModel.engine.offset
        recorder.run(viewModel, for: 1)
        #expect(viewModel.engine.offset > left)

        viewModel.drag(by: -2 * viewModel.lineHeight)
        await viewModel.recordButtonTapped()
        #expect(viewModel.isRecording)
        await viewModel.stopRecording(openReview: false)
        await viewModel.recordButtonTapped()
        let resumed = viewModel.engine.offset
        recorder.run(viewModel, for: 1)
        #expect(viewModel.isPlaying && viewModel.engine.offset > resumed)
        await viewModel.stopRecording(openReview: false)
        await viewModel.disappear()
    }

    @Test func aDragWhilePausedStaysPaused() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.drag(by: -2 * viewModel.lineHeight)
        viewModel.dragEnded()
        let left = viewModel.engine.offset
        recorder.run(viewModel, for: 2)
        #expect(!viewModel.isPlaying && viewModel.engine.offset == left && left > 0)
        await viewModel.disappear()
    }
}
