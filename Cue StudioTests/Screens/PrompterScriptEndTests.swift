//
//  PrompterScriptEndTests.swift
//  Cue Studio
//

import Foundation
import Testing
@testable import Cue_Studio

/// "Stop when script ends" in the recorder (`PrompterViewModel+ScriptEnd`): 5 s of quiet after the last word, held by speaking, kept
/// recording by a tap. The countdown itself is `ScriptEndCountdownTests`.
@MainActor
@Suite("PrompterScriptEnd")
struct PrompterScriptEndTests {
    /// Recording, the whole script read: the text at its end.
    private func readToTheEnd(_ recorder: ContinuationRecorder) async throws -> PrompterViewModel {
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: nil)
        try #require(!viewModel.showsStopWarning, "the script's video has no length goal to ask about")
        return viewModel
    }

    @Test func stopsFiveSecondsAfterTheLastWord() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = try await readToTheEnd(recorder)
        await Wait.until { viewModel.scriptEndSecondsLeft == 5 }
        #expect(viewModel.isRecording, "the last line is never cut")
        recorder.clock.now += 2.1
        await Wait.until { viewModel.scriptEndSecondsLeft == 3 }
        recorder.clock.now += 3
        await Wait.until { !viewModel.isRecording }
        #expect(viewModel.scriptEndSecondsLeft == nil)
        await viewModel.disappear()
    }

    /// An ending said off the script: the take goes on while they speak, and 5 s of quiet after it ends it.
    @Test func speakingHoldsTheStop() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = try await readToTheEnd(recorder)
        await Wait.until { viewModel.scriptEndSecondsLeft == 5 }
        viewModel.noteScriptEndVoice(true, at: recorder.clock.now + 1)
        await Wait.until { viewModel.scriptEndSecondsLeft == nil }
        recorder.clock.now += 20
        try await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.isRecording, "speaking holds the countdown")
        viewModel.noteScriptEndVoice(false, at: recorder.clock.now)
        await Wait.until { viewModel.scriptEndSecondsLeft == 5 }
        recorder.clock.now += 5
        await Wait.until { !viewModel.isRecording }
        await viewModel.disappear()
    }

    @Test func aTapKeepsTheTakeRecording() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = try await readToTheEnd(recorder)
        await Wait.until { viewModel.scriptEndSecondsLeft == 5 }
        viewModel.keepRecordingPastTheEnd()
        #expect(viewModel.scriptEndSecondsLeft == nil)
        recorder.clock.now += 30
        try await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.isRecording, "kept recording until Stop")
        await viewModel.recordButtonTapped()
        #expect(!viewModel.isRecording)
        await viewModel.disappear()
    }

    /// ⤒ while it counts: the creator reads again, and nothing stops the take until the end comes again.
    @Test func backToTheTopStopsTheCountdown() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = try await readToTheEnd(recorder)
        await Wait.until { viewModel.scriptEndSecondsLeft == 5 }
        viewModel.rewind()
        #expect(viewModel.scriptEndSecondsLeft == nil)
        recorder.clock.now += 10
        try await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.isRecording)
        await viewModel.disappear()
    }

    @Test func offTheTakeRecordsUntilStop() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        recorder.preferences.camera.stopsWhenScriptEnds = false
        let viewModel = try await readToTheEnd(recorder)
        recorder.clock.now += 10
        try await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.isRecording && viewModel.scriptEndSecondsLeft == nil)
        await viewModel.disappear()
    }
}
