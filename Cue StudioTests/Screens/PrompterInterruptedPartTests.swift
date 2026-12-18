//
//  PrompterInterruptedPartTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A take the system ends by itself (a call, Siri or an alarm taking the camera; the iPhone full) in the middle of the script (1.0.4 parts):
/// what the movie output finished is kept and the toast says why it stopped. After a call the camera stays with the text where the next
/// part starts, as after a Stop there; a full iPhone opens the take's review instead, since the camera couldn't record the next part. One
/// ended before a word was read opens its review, like a silent take (QA 18/12/2026).
@MainActor
@Suite("Prompter interrupted part")
struct PrompterInterruptedPartTests {
    private let script = ContinuationData.script()

    private func clip() -> RecordedClip {
        RecordedClip(url: URL.temporaryDirectory.appending(path: "take-\(UUID().uuidString).mov"), duration: 20)
    }

    @Test func aCallMidScriptLeavesAPartAndTheNextStartsWhereItStopped() async {
        let reason = RecordingEndReason.interrupted
        let recorder = ContinuationRecorder(script: script)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        recorder.camera.onRecordingEnded?(clip(), reason)
        #expect(!viewModel.isRecording)
        #expect(recorder.takes.takes.count == 1, "what the system finished is kept")
        #expect(recorder.toast.message == reason.toast)
        #expect(viewModel.reviewingTake == nil && viewModel.partsNote == .partIn(1), "a part: the camera stays, its card saying it is in")
        recorder.layOut(viewModel)
        #expect(recorder.words(at: viewModel.layoutAnchor?.place) == "segunda parte o", "the next part starts where the take was cut")
        await viewModel.disappear()
    }

    @Test func aFullIPhoneMidScriptOpensTheTakesReview() async {
        let recorder = ContinuationRecorder(script: script)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        recorder.camera.onRecordingEnded?(clip(), .storageFull)
        #expect(!viewModel.isRecording)
        #expect(recorder.takes.takes.count == 1, "what the system finished is kept")
        #expect(recorder.toast.message == "Storage full · Take saved")
        #expect(viewModel.reviewingTake?.number == 1, "no room for a next part: the take's review, not the camera")
        await viewModel.disappear()
    }

    @Test func aCallBeforeAWordIsReadOpensTheTakesReview() async {
        let recorder = ContinuationRecorder(script: script)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        recorder.camera.onRecordingEnded?(clip(), .interrupted)
        #expect(recorder.takes.takes.count == 1)
        #expect(recorder.toast.message == "Interrupted · Take saved")
        #expect(viewModel.reviewingTake?.number == 1, "nothing read: no part, its review")
        #expect(viewModel.partsNote == nil)
        await viewModel.disappear()
    }
}
