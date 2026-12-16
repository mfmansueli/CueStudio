//
//  PrompterViewModelSetupTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

/// Creator Setup in the recording pipeline (`PrompterViewModel+Setup`): defaults, platform
/// recommendations, changes for one take, a missing mic and the remote.
@MainActor
@Suite("PrompterViewModel setup")
struct PrompterViewModelSetupTests {
    private struct Scenario {
        let viewModel: PrompterViewModel
        let camera: FakeCamera
        let microphones: FakeMicrophones
        let transport: FakeRemoteTransport
        let remote: RemoteControlService
        let preferences: PreferencesService
        let takes: TakeLibraryService
        let toast: ToastService
        let defaults: TestDefaults
    }

    private func makeScenario(
        script: Script? = TestData.script(text: TestData.words(2000), platform: .tiktok),
        mode: PrompterMode = .selfie,
        setup: CreatorSetup = CreatorSetupTests.usual()
    ) -> Scenario {
        let defaults = TestDefaults()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: script.map { [$0] } ?? []))
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository())
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.creatorSetup = setup
        preferences.camera.countdown = .off
        let profile = CreatorProfileService(defaults: defaults.defaults)
        profile.profile.monetizationGoals = false
        let camera = FakeCamera()
        // Studio with no camera (a Mac, no permission) listens through the meter, as before it recorded.
        if mode == .studio { camera.status = .unavailable }
        let microphones = FakeMicrophones()
        microphones.inputs = [FakeMicrophones.iPhone, FakeMicrophones.airPods]
        let transport = FakeRemoteTransport()
        let remote = RemoteControlService(transport: transport, makeCode: { "ABC234" })
        let toast = ToastService()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script?.id, mode: mode),
            library: library, takes: takes, preferences: preferences, profile: profile, rules: TestData.rulesService(),
            camera: camera, audio: FakeAudioMeter(), microphones: microphones, speech: FakeSpeechTranscriber(),
            languages: TestData.languages(defaults: defaults.defaults),
            remote: remote, toast: toast
        )
        return Scenario(
            viewModel: viewModel, camera: camera, microphones: microphones, transport: transport, remote: remote,
            preferences: preferences, takes: takes, toast: toast, defaults: defaults
        )
    }

    // MARK: - Creator defaults

    /// Test 2: a new recording starts from the Creator Setup.
    @Test func aNewRecordingStartsFromTheCreatorSetup() async {
        let scenario = makeScenario(setup: {
            var setup = CreatorSetupTests.usual()
            setup.resolution = .hd1080
            return setup
        }())
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        let started = scenario.camera.startedSettings.last
        #expect(started?.lens == .front)
        #expect(started?.microphoneID == "airpods-pro")
        #expect(started?.aspect == .portrait)
        #expect(scenario.viewModel.session.prompter.size == 36)
        #expect(scenario.viewModel.session.prompter.speed == 1.2)
        #expect(!scenario.viewModel.showsRecommendation)
        #expect(scenario.viewModel.captureSummary == BidiText.list(["1080p", "9:16"]))
        await scenario.viewModel.disappear()
    }

    @Test func freestyleUsesTheCreatorSetupWithoutARecommendation() async {
        let scenario = makeScenario(script: nil)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.camera.startedSettings.last?.resolution == .uhd4K)
        #expect(scenario.viewModel.session.recommendation == nil)
        #expect(!scenario.viewModel.showsRecommendation)
        await scenario.viewModel.disappear()
    }

    // MARK: - Recommendations

    /// Test 3: 4K by default, 1080p recommended for TikTok: the card lists that change against the screen.
    @Test func aRecommendationListsWhatWouldChange() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.viewModel.showsRecommendation)
        #expect(scenario.viewModel.recommendationChanges.map(\.item) == [.field(.quality)])
        #expect(scenario.viewModel.recommendationChanges.first?.values == "4K → 1080p")
        #expect(scenario.viewModel.session.recommendation?.title == "Recommended for TikTok")
        // Shown, not applied.
        #expect(scenario.camera.startedSettings.last?.resolution == .uhd4K)
        await scenario.viewModel.disappear()
    }

    /// CAM-12: a camera that can't record 4K (an iPad's front camera) is never promised 4K: the chip says 1080p, and a network's 4K
    /// recommendation asks nothing.
    @Test func theChipAndTheRecommendationSayWhatTheCameraRecords() async {
        // The setup asks 4K; the camera records 1080p.
        let capped = makeScenario(script: nil)
        capped.camera.bestRecordable = .hd1080
        defer { capped.defaults.tearDown() }
        await capped.viewModel.appear()
        #expect(capped.viewModel.captureSummary == BidiText.list(["1080p", "9:16"]))
        await capped.viewModel.disappear()

        // YouTube recommends 4K over a 1080p setup: with that camera, nothing to change in quality.
        let youtube = makeScenario(script: TestData.script(text: TestData.words(2000), platform: .youtube), setup: {
            var setup = CreatorSetupTests.usual()
            setup.resolution = .hd1080
            return setup
        }())
        youtube.camera.bestRecordable = .hd1080
        defer { youtube.defaults.tearDown() }
        await youtube.viewModel.appear()
        #expect(youtube.viewModel.session.recommendation?.values.resolution == .hd1080)
        #expect(!youtube.viewModel.recommendationChanges.contains { $0.item == .field(.quality) })
        await youtube.viewModel.disappear()
    }

    /// CAM-3: with the camera's image across the screen (an iPad in landscape), the chip says the file's size: 9:16 cut from 1080p.
    @Test func inLandscapeTheChipSaysTheCroppedSize() async {
        let scenario = makeScenario(setup: {
            var setup = CreatorSetupTests.usual()
            setup.resolution = .hd1080
            return setup
        }())
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.cameraImageMoved(to: CGRect(x: 0, y: 100, width: 1180, height: 664))
        #expect(scenario.viewModel.captureSummary == BidiText.list(["606×1080", "9:16"]))
        scenario.viewModel.cameraImageMoved(to: CGRect(x: 0, y: 44, width: 402, height: 715))
        #expect(scenario.viewModel.captureSummary == BidiText.list(["1080p", "9:16"]))
        await scenario.viewModel.disappear()
    }

    @Test func aLandscapeCropIsNamedOnlyWhenItLosesPixels() {
        #expect(PrompterViewModel.landscapeCropSize(resolution: .hd1080, aspect: .portrait) == CGSize(width: 606, height: 1080))
        #expect(PrompterViewModel.landscapeCropSize(resolution: .hd1080, aspect: .landscape) == nil)
    }

    /// Test 4: Use Recommended → this session in 1080p; the default stays 4K.
    /// The resolution the camera was last set up with (applied, or started with): what it records in.
    private func cameraResolution(_ scenario: Scenario) -> VideoResolution? {
        (scenario.camera.appliedSettings.last ?? scenario.camera.startedSettings.last)?.resolution
    }

    @Test func useRecommendedChangesThisSessionOnly() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.useRecommendedSetup()
        #expect(scenario.viewModel.session.camera.resolution == .hd1080)
        #expect(scenario.preferences.camera.resolution == .uhd4K)
        #expect(PreferencesService(defaults: scenario.defaults.defaults).camera.resolution == .uhd4K)
        #expect(scenario.viewModel.session.captureSource == .recommended(.tiktok))
        #expect(!scenario.viewModel.showsRecommendation)
        #expect(scenario.toast.message == "Using TikTok setup")

        // The screen hands the session's camera to the camera when it changes (`cameraSettingsChanged`).
        await scenario.viewModel.cameraSettingsChanged()
        await scenario.viewModel.recordButtonTapped()
        #expect(cameraResolution(scenario) == .hd1080)
        await scenario.viewModel.stopRecording(openReview: false)
        #expect(scenario.takes.takes.first?.resolution == .hd1080)
        await scenario.viewModel.disappear()
    }

    /// Test 5: Keep as is → this session in 4K, nothing changed.
    @Test func keepAsIsRecordsWithWhatIsOnScreen() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        let before = scenario.viewModel.session.current
        scenario.viewModel.keepAsIs()
        #expect(scenario.viewModel.session.current == before)
        #expect(scenario.viewModel.session.camera.resolution == .uhd4K)
        #expect(!scenario.viewModel.showsRecommendation)
        await scenario.viewModel.cameraSettingsChanged()
        await scenario.viewModel.recordButtonTapped()
        #expect(cameraResolution(scenario) == .uhd4K)
        await scenario.viewModel.disappear()
    }

    @Test func recordingWithoutAnsweringKeepsTheCreatorSetup() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        #expect(cameraResolution(scenario) == .uhd4K)
        #expect(scenario.viewModel.session.choice == .keepAsIs)
        await scenario.viewModel.stopRecording(openReview: false)
        #expect(!scenario.viewModel.showsRecommendation)
        await scenario.viewModel.disappear()
    }

    /// Test 6: Front by default; the creator flips to the back camera and back to front for this
    /// video: the session and the default are both front.
    @Test func manualChangesAreForThisTakeOnly() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.flipCamera()
        #expect(scenario.viewModel.session.camera.lens == .wide)
        #expect(scenario.viewModel.session.source(of: .camera) == .thisTake)
        #expect(scenario.preferences.camera.lens == .front)
        scenario.viewModel.flipCamera()
        #expect(scenario.viewModel.session.camera.lens == .front)
        #expect(scenario.viewModel.session.source(of: .camera) == .creatorSetup)
        #expect(scenario.preferences.camera.lens == .front)
        await scenario.viewModel.disappear()
    }

    @Test func backToMySetupDropsTheSessionsChanges() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.useRecommendedSetup()
        scenario.viewModel.session.camera.aspect = .square
        scenario.viewModel.setSpeed(1.8)
        scenario.viewModel.backToCreatorSetup()
        #expect(scenario.viewModel.session.current == scenario.preferences.creatorSetup)
        await scenario.viewModel.disappear()
    }

    @Test func theSetupPillOpensThisTakeButNotWhileRecording() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.openRecordingSetup()
        #expect(scenario.viewModel.sheet == .recordingSetup)
        scenario.viewModel.sheet = nil
        await scenario.viewModel.recordButtonTapped()
        scenario.viewModel.openRecordingSetup()
        #expect(scenario.viewModel.sheet == nil)
        await scenario.viewModel.disappear()
    }

    // MARK: - Fallbacks

    /// Test 7: AirPods saved, AirPods gone: the take still records, with a quiet notice.
    @Test func aMissingMicrophoneFallsBackWithANotice() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.microphones.inputs = [FakeMicrophones.iPhone]
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == "No AirPods Pro · Using iPhone Microphone")
        scenario.toast.dismiss()
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.isRecording)
        // Once is enough.
        #expect(scenario.toast.message == nil)
        await scenario.viewModel.disappear()
    }

    /// Automatic with AirPods connected: the iPhone's mic records and listens, said once, and Undo takes the AirPods for this take.
    @Test func automaticLeavesConnectedAirPodsOutOnceWithUndo() async {
        let scenario = makeScenario(setup: Self.automaticSetup())
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == "Using the iPhone Microphone mic, not AirPods Pro")
        #expect(scenario.preferences.toldAutomaticMicrophone)
        scenario.toast.action?.perform()
        #expect(scenario.viewModel.session.camera.microphoneID == "airpods-pro")
        #expect(scenario.microphones.selected.last == "airpods-pro")
        // The creator's usual mic stays Automatic.
        #expect(scenario.preferences.creatorSetup.microphone == .automatic)
        await scenario.viewModel.disappear()
    }

    /// The notice's Undo is still on screen when the creator taps Record (no countdown): tapped then, it would move the mic mid-take,
    /// the take's sound switching to the headset's partway through. It changes nothing once the take records.
    @Test func automaticUndoDuringATakeLeavesTheMicAlone() async {
        let scenario = makeScenario(setup: Self.automaticSetup())
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        let undo = scenario.toast.action
        #expect(undo != nil)
        let selected = scenario.microphones.selected
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.isRecording)
        undo?.perform()
        #expect(scenario.viewModel.session.camera.microphoneID == nil)
        #expect(scenario.microphones.selected == selected, "no mic is picked mid-take")
        await scenario.viewModel.disappear()
    }

    @Test func automaticSaysItOnlyOnce() async {
        let scenario = makeScenario(setup: Self.automaticSetup())
        defer { scenario.defaults.tearDown() }
        scenario.preferences.toldAutomaticMicrophone = true
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == nil)
        await scenario.viewModel.disappear()
    }

    @Test func automaticWithoutAHeadsetSaysNothing() async {
        let scenario = makeScenario(setup: Self.automaticSetup())
        defer { scenario.defaults.tearDown() }
        scenario.microphones.inputs = [FakeMicrophones.iPhone, FakeMicrophones.usbMic]
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == nil)
        #expect(!scenario.preferences.toldAutomaticMicrophone)
        await scenario.viewModel.disappear()
    }

    /// AirPods that connect after the recorder opened aren't named as the take starts: Undo would move the mic mid-take. The notice
    /// waits for the next time the camera starts (a retake).
    @Test func aHeadsetThatConnectsBeforeATakeIsToldAfterItNotDuringIt() async {
        let scenario = makeScenario(setup: Self.automaticSetup())
        defer { scenario.defaults.tearDown() }
        scenario.microphones.inputs = [FakeMicrophones.iPhone]
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == nil)
        scenario.microphones.inputs = [FakeMicrophones.iPhone, FakeMicrophones.airPods]
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.isRecording)
        #expect(scenario.toast.message == nil, "no Undo that would change the mic mid-take")
        #expect(!scenario.preferences.toldAutomaticMicrophone)
        await scenario.viewModel.stopRecording()
        await scenario.viewModel.retake()
        #expect(scenario.toast.message == "Using the iPhone Microphone mic, not AirPods Pro")
        #expect(scenario.preferences.toldAutomaticMicrophone)
        await scenario.viewModel.disappear()
    }

    /// Studio listens through the meter, not the camera: the same notice once the meter starts.
    @Test func studioSaysItToo() async {
        let scenario = makeScenario(mode: .studio, setup: Self.automaticSetup())
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await Wait.until { scenario.toast.message != nil }
        #expect(scenario.toast.message == "Using the iPhone Microphone mic, not AirPods Pro")
        #expect(scenario.microphones.selected == [nil], "the meter listens with Automatic's pick")
        await scenario.viewModel.disappear()
    }

    /// Studio has no camera to apply the setup's mic: the meter listens with the one picked.
    @Test func studioListensWithThePickedMic() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await Wait.until { !scenario.microphones.selected.isEmpty }
        #expect(scenario.microphones.selected == ["airpods-pro"])
        #expect(scenario.toast.message == nil)
        await scenario.viewModel.disappear()
    }

    private static func automaticSetup() -> CreatorSetup {
        var setup = CreatorSetupTests.usual()
        setup.microphone = .automatic
        return setup
    }

    @Test func aConnectedMicrophoneNeedsNoNotice() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == nil)
        await scenario.viewModel.disappear()
    }

    @Test func aMissingCameraFallsBackWithANotice() async {
        let scenario = makeScenario(setup: {
            var setup = CreatorSetup()
            setup.lens = .telephoto
            return setup
        }())
        defer { scenario.defaults.tearDown() }
        scenario.camera.missingLenses = [.telephoto]
        await scenario.viewModel.appear()
        #expect(scenario.toast.message == "No Back · Telephoto · Using Front")
        await scenario.viewModel.disappear()
    }

    // MARK: - Remote

    @Test func theRemoteDrivesTheText() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        scenario.remote.startHosting()
        scenario.transport.emit(.connected(deviceName: "iPad"))
        await scenario.viewModel.appear()

        scenario.transport.emit(.received(.command(.togglePlay)))
        #expect(scenario.viewModel.isPlaying)
        // Each press is one stop of the speed slider (0.1× of the natural pace, `SpeedScale`), from the stop the speed is nearest.
        let start = SpeedScale.nearestStop(toSpeed: scenario.viewModel.session.prompter.speed)
        let faster = SpeedScale.speed(forMultiple: SpeedScale.stops[start + 1])
        scenario.transport.emit(.received(.command(.faster)))
        #expect(scenario.viewModel.session.prompter.speed == faster)
        scenario.transport.emit(.received(.command(.slower)))
        scenario.transport.emit(.received(.command(.slower)))
        let slowest = SpeedScale.speed(forMultiple: SpeedScale.stops[start - 1])
        #expect(scenario.viewModel.session.prompter.speed == slowest)
        scenario.transport.emit(.received(.command(.pause)))
        #expect(!scenario.viewModel.isPlaying)

        let last = scenario.transport.sentStatuses.last
        #expect(last?.scriptTitle == "Test script")
        #expect(last?.isPlaying == false)
        #expect(last?.speed == slowest)
        // Speed from the remote is for this session too.
        #expect(scenario.preferences.prompter.speed == 1.2)

        await scenario.viewModel.disappear()
        #expect(scenario.transport.sentStatuses.last == .idle)
    }

    /// The second device's big button records and stops a take the way the Apple Watch does, and its status says the take's number
    /// and how long it has recorded.
    @Test func theRemoteRecordsAndStopsATake() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.remote.startHosting()
        scenario.transport.emit(.connected(deviceName: "iPad"))
        await scenario.viewModel.appear()
        #expect(scenario.transport.sentStatuses.last?.canRecord == true)
        #expect(scenario.transport.sentStatuses.last?.takeNumber == 1)

        scenario.transport.emit(.received(.command(.record)))
        await Wait.until { scenario.viewModel.isRecording }
        #expect(scenario.viewModel.isRecording)
        #expect(scenario.transport.sentStatuses.last?.isRecording == true)
        #expect(scenario.transport.sentStatuses.last?.recordingElapsed != nil)

        scenario.transport.emit(.received(.command(.stop)))
        await Wait.until { !scenario.takes.takes.isEmpty }
        #expect(!scenario.viewModel.isRecording)
        #expect(scenario.takes.takes.count == 1)
        await scenario.viewModel.disappear()
    }

    @Test func theRemoteSheetOpensFromThePrompter() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.openRemoteControl()
        #expect(scenario.viewModel.sheet == .remote)
    }
}
