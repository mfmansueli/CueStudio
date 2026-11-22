//
//  PrompterReviewHoldsWorkTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A take asked for from the Apple Watch or Remote while the take's review holds work (an export, the share sheet, the editor): the review
/// stays and the device hears it couldn't start, instead of the review closing over a video still on its way out. With nothing held, the
/// device's Record leaves the review for the next take, as before.
@MainActor
@Suite("Prompter: a review holding work keeps its take")
struct PrompterReviewHoldsWorkTests {
    private struct Scenario {
        let viewModel: PrompterViewModel
        let camera: FakeCamera
        let defaults: TestDefaults
    }

    private func makeScenario() -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: "One two three four.\nFive six seven eight.")
        let take = TestData.take(scriptID: script.id)
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        let camera = FakeCamera()
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: .selfie, reviewTakeID: take.id),
            library: library, takes: takes, preferences: preferences,
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(),
            camera: camera, audio: FakeAudioMeter(), microphones: FakeMicrophones(), speech: FakeSpeechTranscriber(),
            languages: TestData.languages(defaults: defaults.defaults), remote: RemoteControlService(transport: FakeRemoteTransport()),
            toast: ToastService(), microphone: MicrophoneAccess(isDenied: { false }), speechRestartDelay: .milliseconds(20)
        )
        return Scenario(viewModel: viewModel, camera: camera, defaults: defaults)
    }

    @Test func theWatchsRecordWaitsWhileTheReviewExports() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        let review = scenario.viewModel.reviewingTake
        #expect(review != nil)
        scenario.viewModel.reviewHoldsWork = true
        let command = WatchCommand(action: .record)
        scenario.viewModel.handle(watchCommand: command)
        await Wait.until { scenario.viewModel.watchAnswer == command.id }
        #expect(scenario.viewModel.reviewingTake?.id == review?.id, "the review and its export stay")
        #expect(!scenario.viewModel.isRecording && scenario.viewModel.countdown == nil)
        #expect(scenario.viewModel.watchOutcome == .failedStart, "the wrist hears it couldn't start")
        await scenario.viewModel.disappear()
    }

    @Test func theRemotesRecordWaitsWhileTheReviewHoldsWork() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.reviewHoldsWork = true
        await scenario.viewModel.recordFromAnotherDevice()
        #expect(scenario.viewModel.reviewingTake != nil)
        #expect(!scenario.viewModel.isRecording)
        await scenario.viewModel.disappear()
    }

    @Test func withNothingHeldTheWatchsRecordLeavesTheReviewForTheNextTake() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.viewModel.reviewingTake != nil)
        await scenario.viewModel.recordFromAnotherDevice()
        #expect(scenario.viewModel.reviewingTake == nil, "Record another: the review gives way to the camera")
        await scenario.viewModel.disappear()
    }
}
