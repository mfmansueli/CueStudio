//
//  QuickEditVoiceOverStopTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A narration that stops without Stop never leaves the screen recording: the video stopping under it (its end, Pause) or a
/// call or another app taking the microphone keeps what was recorded (and says why); a file that can't be written is dropped
/// and said. Leaving the editor while recording keeps the narration in the draft.
@MainActor
@Suite("Quick edit: a voice-over stopping on its own")
struct QuickEditVoiceOverStopTests {
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let recorder: FakeVoiceRecorder
        let drafts: FakeDraftStore
    }

    private func makeScenario(edit: TakeEdit? = nil) async -> Scenario {
        var take = TestData.take(scriptID: nil, number: 1)
        take.duration = 20
        take.edit = edit
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 20
        let recorder = FakeVoiceRecorder()
        let drafts = FakeDraftStore()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor, drafts: drafts, toast: ToastService(),
            player: FakeEditPlayback(), mediaImporter: FakeMediaImporter(), recorder: recorder, styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        return Scenario(viewModel: viewModel, recorder: recorder, drafts: drafts)
    }

    /// A freeze, a reverse or an import still running would land under the narration: Record waits for it, and says so.
    @Test func recordWaitsForWorkStillRunning() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.isImportingMedia = true
        await viewModel.audio.startVoiceOver()
        #expect(!viewModel.audio.isRecordingVoiceOver)
        #expect(viewModel.toast.message == "Still working · Record when it finishes")
        viewModel.isImportingMedia = false
        await viewModel.audio.startVoiceOver()
        #expect(viewModel.audio.isRecordingVoiceOver)
    }

    /// The narration stays where it was recorded over, even if a change lands during the take, and no tool reaches the edit
    /// while it records.
    @Test func aNarrationKeepsThePlaceItStartedAt() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.player.seek(to: 5)
        await viewModel.audio.startVoiceOver()
        viewModel.perform(.splitClip)
        #expect(viewModel.edit.timeline.segments.count == 1)
        // A change that lands anyway (a job started before Record): the clip plays twice as fast.
        viewModel.updateClip { $0.speed = 2 }
        viewModel.audio.stopVoiceOver()
        #expect(viewModel.edit.voiceOvers.first.map { abs($0.anchor - 5) < 0.000_1 } == true)
    }

    /// A montage: the take (0–20 s), then 5 s of another recording. A narration recorded, or a voice made, over the other recording
    /// plays there, not at the second of the take that has that recording's number.
    @Test func aNarrationOverAnotherRecordingOfAMontagePlaysThere() async throws {
        var montage = TakeEdit(sourceDuration: 20, aspect: .portrait)
        montage.timeline.insertClip(source: UUID(), duration: 5)
        let scenario = await makeScenario(edit: montage)
        let viewModel = scenario.viewModel
        try #require(viewModel.edit.timeline.isArranged)
        viewModel.player.seek(to: 22)
        await viewModel.audio.startVoiceOver()
        viewModel.audio.stopVoiceOver()
        let recorded = try #require(viewModel.edit.voiceOvers.first?.editedSpan(in: viewModel.edit.timeline))
        #expect(abs(recorded.start - 22) < 0.01, "recorded at 22 s, plays at \(recorded.start) s")
        viewModel.player.seek(to: 21)
        viewModel.audio.addSpoken(SpokenNarration(text: "Uma voz", voiceID: "pt.felipe", language: "pt-BR"), fileName: "voice.m4a", duration: 1)
        let spoken = try #require(viewModel.edit.voiceOvers.last?.editedSpan(in: viewModel.edit.timeline))
        #expect(abs(spoken.start - 21) < 0.01, "made at 21 s, plays at \(spoken.start) s")
    }

    /// Record tapped again while the microphone is still switching on (AirPods take a moment, and the button still says Record): one
    /// recording, never a second one started over the first.
    @Test func recordTappedAgainWhileStartingStartsOnce() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.recorder.holdsNextStart = true
        let first = Task { await viewModel.audio.startVoiceOver() }
        await Wait.until { scenario.recorder.starts == 1 }
        await viewModel.audio.startVoiceOver()
        scenario.recorder.finishStarting()
        await first.value
        #expect(scenario.recorder.starts == 1)
        #expect(viewModel.audio.isRecordingVoiceOver)
    }

    /// The panel left (✓, another tool) or the editor left while the microphone was still switching on: the recording doesn't start
    /// after all, with no Stop on screen.
    @Test(arguments: [false, true])
    func aRecordingStillStartingWhenThePanelIsLeftNeverStarts(leavingTheEditor: Bool) async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.panel = .voiceOver
        scenario.recorder.holdsNextStart = true
        let start = Task { await viewModel.audio.startVoiceOver() }
        await Wait.until { scenario.recorder.starts == 1 }
        if leavingTheEditor { viewModel.cancel() } else { viewModel.panel = nil }
        scenario.recorder.finishStarting()
        await start.value
        #expect(!viewModel.audio.isRecordingVoiceOver)
        #expect(scenario.recorder.cancelled)
        #expect(viewModel.audio.recordingStart == nil)
        #expect(!viewModel.player.isPlaying)
    }

    /// Cue going inactive while Record starts (the microphone's own alert, Control Center) is no leaving: Allow records.
    @Test func aRecordingStillStartingWhenCueGoesInactiveStillStarts() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        viewModel.panel = .voiceOver
        scenario.recorder.holdsNextStart = true
        let start = Task { await viewModel.audio.startVoiceOver() }
        await Wait.until { scenario.recorder.starts == 1 }
        viewModel.becameInactive()
        scenario.recorder.finishStarting()
        await start.value
        #expect(viewModel.audio.isRecordingVoiceOver)
        #expect(!scenario.recorder.cancelled)
    }

    @Test func aCallKeepsWhatWasRecorded() async {
        let scenario = await makeScenario()
        await scenario.viewModel.audio.startVoiceOver()
        #expect(scenario.viewModel.audio.isRecordingVoiceOver)
        scenario.recorder.stopOnItsOwn(.interrupted)
        #expect(!scenario.viewModel.audio.isRecordingVoiceOver)
        #expect(scenario.viewModel.edit.voiceOvers.count == 1)
        #expect(scenario.viewModel.toast.message == "Recording stopped · Another app took the microphone")
    }

    @Test func aFileThatCantBeWrittenIsDroppedAndSaid() async {
        let scenario = await makeScenario()
        var failures: [EditorFailureReport] = []
        scenario.viewModel.reportFailure = { failures.append($0) }
        await scenario.viewModel.audio.startVoiceOver()
        scenario.recorder.stopOnItsOwn(.failed)
        #expect(!scenario.viewModel.audio.isRecordingVoiceOver)
        #expect(scenario.recorder.cancelled)
        #expect(scenario.viewModel.edit.voiceOvers.isEmpty)
        #expect(scenario.viewModel.toast.message == "Couldn't record the voice-over · Try again")
        #expect(failures.map(\.operation) == ["voiceOverRecord"])
    }

    @Test func theVideoStoppingStopsTheNarrationAndKeepsIt() async throws {
        let scenario = await makeScenario()
        let player = try #require(scenario.viewModel.player as? FakeEditPlayback)
        await scenario.viewModel.audio.startVoiceOver()
        #expect(player.isPlaying)
        player.playToTheEnd()
        #expect(!scenario.viewModel.audio.isRecordingVoiceOver)
        #expect(scenario.viewModel.edit.voiceOvers.count == 1)
        // Pause does it too.
        await scenario.viewModel.audio.startVoiceOver()
        scenario.viewModel.togglePlayback()
        #expect(!scenario.viewModel.audio.isRecordingVoiceOver)
        #expect(scenario.viewModel.edit.voiceOvers.count == 2)
    }

    @Test func stopAddsTheNarrationOnce() async {
        let scenario = await makeScenario()
        await scenario.viewModel.audio.startVoiceOver()
        scenario.viewModel.audio.stopVoiceOver()
        #expect(scenario.viewModel.edit.voiceOvers.count == 1)
        #expect(!scenario.viewModel.audio.isRecordingVoiceOver)
    }

    @Test func leavingWhileRecordingKeepsTheNarrationInTheDraft() async throws {
        let scenario = await makeScenario()
        await scenario.viewModel.audio.startVoiceOver()
        scenario.viewModel.cancel()
        #expect(!scenario.recorder.cancelled)
        let draft = try #require(scenario.drafts.drafts.values.first)
        #expect(draft.edit.voiceOvers.count == 1)
    }
}
