//
//  PrompterForEditTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The recorder over the editor, for one more clip of the video being edited (the timeline's "+" › Camera).
@MainActor
@Suite("Prompter for an edit")
struct PrompterForEditTests {
    private struct Scenario {
        let viewModel: PrompterViewModel
        let takes: TakeLibraryService
        let preferences: PreferencesService
        let remote: FakeRemoteTransport
        let defaults: TestDefaults
    }

    /// An edited take in 4:5, 4K at 60, of a script for a network with a length to reach; the Creator Setup says 9:16, 1080p at 30.
    private func makeScenario() throws -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: TestData.words(60))
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let edited = Take(
            scriptID: script.id, scriptTitle: "Morning", scriptVersion: 1, number: 1, duration: 20, fileName: "edited.mov",
            resolution: .uhd4K, frameRate: .fps60, aspect: .square, platform: .tiktok
        )
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [edited]))
        takes.load()
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        let transport = FakeRemoteTransport()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: .selfie, platform: .tiktok, editedTakeID: edited.id),
            library: library, takes: takes, preferences: preferences, profile: CreatorProfileService(defaults: defaults.defaults),
            rules: TestData.rulesService(), camera: FakeCamera(), audio: FakeAudioMeter(), microphones: FakeMicrophones(),
            speech: FakeSpeechTranscriber(), languages: TestData.languages(defaults: defaults.defaults),
            remote: RemoteControlService(transport: transport), toast: ToastService(),
            microphone: MicrophoneAccess(isDenied: { false })
        )
        return Scenario(viewModel: viewModel, takes: takes, preferences: preferences, remote: transport, defaults: defaults)
    }

    @Test func theClipIsFiledAndGoesToTheEditInsteadOfItsReview() async throws {
        let scenario = try makeScenario()
        defer { scenario.defaults.tearDown() }
        var handed: [Take] = []
        scenario.viewModel.onClipForEdit = { handed.append($0) }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.isRecording)
        await scenario.viewModel.recordButtonTapped()
        // Two seconds are enough: no length to reach is asked of one part of a video.
        #expect(!scenario.viewModel.showsStopWarning)
        #expect(handed.count == 1)
        #expect(scenario.viewModel.reviewingTake == nil)
        #expect(scenario.takes.takes.count == 2)
        #expect(scenario.takes.take(id: handed.first?.id) != nil, "the clip is in Takes too")
    }

    @Test func itRecordsInTheEditedVideosFormatAndLeavesTheCreatorSetupAlone() async throws {
        let scenario = try makeScenario()
        defer { scenario.defaults.tearDown() }
        let setup = scenario.preferences.creatorSetup
        #expect(scenario.viewModel.session.camera.aspect == .square)
        #expect(scenario.viewModel.session.camera.resolution == .uhd4K)
        #expect(scenario.viewModel.session.camera.frameRate == .fps60)
        await scenario.viewModel.appear()
        // Nothing to recommend for one part, and no last take to open another editor from.
        #expect(scenario.viewModel.session.recommendation == nil)
        #expect(scenario.viewModel.lastTake == nil)
        #expect(scenario.viewModel.lastTakeCount == 0)
        await scenario.viewModel.disappear()
        #expect(scenario.preferences.creatorSetup == setup)
    }

    /// Closed mid-take from outside (a notification): the take is filed, as anywhere, and nothing goes into the edit behind the creator.
    @Test func leavingMidTakeFilesItWithoutTouchingTheEdit() async throws {
        let scenario = try makeScenario()
        defer { scenario.defaults.tearDown() }
        var handed = 0
        scenario.viewModel.onClipForEdit = { _ in handed += 1 }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        await scenario.viewModel.disappear()
        #expect(scenario.takes.takes.count == 2)
        #expect(handed == 0)
    }

    /// Closing the recorder and the one over its editor at once: the outer one is told last, and must not take the devices from a recorder
    /// opened meanwhile.
    @Test func aRecorderThatLeftTakesNoDevicesBack() async throws {
        let scenario = try makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.viewModel.camera.onRecordingEnded != nil)
        scenario.viewModel.camera.onRecordingEnded = nil
        scenario.viewModel.takeDevicesBack()
        #expect(scenario.viewModel.camera.onRecordingEnded != nil)
        await scenario.viewModel.disappear()
        scenario.viewModel.takeDevicesBack()
        #expect(scenario.viewModel.camera.onRecordingEnded == nil)
    }
}
