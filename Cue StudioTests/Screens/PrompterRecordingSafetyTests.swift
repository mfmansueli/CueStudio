//
//  PrompterRecordingSafetyTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Recording never loses a take: leaving the prompter mid-take (or while the take is starting) files it, a take the system
/// ends just as Stop comes is filed once, a take holds time in the background until it is filed, and a file the library
/// can't take in stays where it is (for `TakeRecovery`). Nor does it record one nobody sees: none starts behind a take's
/// review, and a sheet left open closes as the take starts.
@MainActor
@Suite("Prompter recording safety")
struct PrompterRecordingSafetyTests {
    private struct Scenario {
        let viewModel: PrompterViewModel
        let camera: FakeCamera
        let repository: FakeTakeRepository
        let takes: TakeLibraryService
        let toast: ToastService
        let grace: FakeApplicationGrace
        let defaults: TestDefaults
    }

    private func makeScenario(countdownTick: Duration = .seconds(1)) -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: TestData.words(60))
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let repository = FakeTakeRepository()
        let takes = TakeLibraryService(repository: repository)
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        let camera = FakeCamera()
        let toast = ToastService()
        let grace = FakeApplicationGrace()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: .selfie),
            library: library, takes: takes, preferences: preferences, profile: CreatorProfileService(defaults: defaults.defaults),
            rules: TestData.rulesService(), camera: camera, audio: FakeAudioMeter(), microphones: FakeMicrophones(),
            speech: FakeSpeechTranscriber(), languages: TestData.languages(defaults: defaults.defaults),
            remote: RemoteControlService(transport: FakeRemoteTransport()), toast: toast,
            microphone: MicrophoneAccess(isDenied: { false }), countdownTick: countdownTick, recordingGrace: { grace.begin() }
        )
        return Scenario(
            viewModel: viewModel, camera: camera, repository: repository, takes: takes, toast: toast, grace: grace, defaults: defaults
        )
    }

    // MARK: - Leaving the prompter

    @Test func leavingMidTakeStopsItAndFilesItWithoutItsReview() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.isRecording)
        await scenario.viewModel.disappear()
        #expect(!scenario.viewModel.isRecording)
        #expect(scenario.takes.takes.count == 1)
        #expect(scenario.takes.takes.first?.duration == scenario.camera.clipDuration)
        #expect(scenario.viewModel.reviewingTake == nil, "the creator left: no review opens behind them")
        #expect(scenario.camera.stopCount >= 1)
    }

    /// A take Cue loses mid-way (closed by the system, out of memory) comes back under its script and the network it was recorded for:
    /// the note is written as the recording starts, and goes once the library has the take.
    @Test func theRecordingCarriesItsScriptAndNetworkFromItsFirstFrame() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let file = URL.temporaryDirectory.appending(path: "take-\(UUID().uuidString).mov")
        scenario.camera.clipURL = file
        defer { TakeRecoveryNote.remove(for: file) }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        let note = try #require(TakeRecoveryNote.read(for: file))
        #expect(note.scriptID == scenario.viewModel.script?.id)
        #expect(note.platform == scenario.viewModel.platform)
        await scenario.viewModel.disappear()
        #expect(scenario.takes.takes.count == 1)
        #expect(TakeRecoveryNote.read(for: file) == nil, "the take is in the library: nothing left to recover")
    }

    /// A take Cue loses mid-way comes back in the frame and with the background it was being recorded with, whatever the Creator
    /// Setup says at the next launch.
    @Test func aTakeLostMidwayComesBackInItsFrameAndBackground() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let folder = URL.temporaryDirectory.appending(path: "lost-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "take-lost.mov")
        try Data("frames".utf8).write(to: file)
        scenario.camera.clipURL = file
        scenario.camera.background.style = .blur
        await scenario.viewModel.appear()
        scenario.viewModel.session.camera.aspect = .square
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.isRecording)
        // Cue ended mid-take: the next launch finds the recording.
        let library = TakeLibraryService(repository: FakeTakeRepository())
        let recovered = await TakeRecovery.recover(
            into: library, camera: CameraSettings(), launchedAt: Date().addingTimeInterval(60), folder: folder
        ) { _ in .recover(duration: 4) }
        #expect(recovered == 1)
        let take = try #require(library.takes.first)
        #expect(take.aspect == .square)
        #expect(take.edit?.background(for: nil)?.style == .blur)
        await scenario.viewModel.disappear()
    }

    @Test func leavingWhileTheTakeIsStartingStillFilesIt() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        // The creator closes the prompter while the camera is still starting the take: `disappear` finds nothing recording yet.
        let viewModel = scenario.viewModel
        scenario.camera.whileStarting = { await viewModel.disappear() }
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.camera.recordingsStarted == 1)
        #expect(!scenario.viewModel.isRecording, "nobody is left to stop it")
        #expect(!scenario.viewModel.isPlaying)
        #expect(scenario.takes.takes.count == 1)
        #expect(scenario.viewModel.reviewingTake == nil)
    }

    // MARK: - A second Record or Stop

    /// A double tap on Record (Countdown off), or the watch or the remote at the same moment: one take, one clock, no countdown over it.
    @Test func aSecondRecordWhileTheTakeStartsChangesNothing() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        let viewModel = scenario.viewModel
        let camera = scenario.camera
        camera.whileStarting = {
            camera.whileStarting = nil
            await viewModel.recordButtonTapped()
            await viewModel.recordFromAnotherDevice()
        }
        await viewModel.recordButtonTapped()
        #expect(camera.recordingsStarted == 1)
        #expect(viewModel.isRecording)
        #expect(viewModel.countdown == nil)
        #expect(viewModel.watchOutcome == nil, "the remote isn't told it failed: the take is starting")
        await viewModel.stopAnyway()
        #expect(scenario.takes.takes.count == 1)
    }

    /// A double tap on Stop (or Stop as the script's end stops the take): the clip is asked for once and filed once.
    @Test func aSecondStopWhileTheTakeIsFiledChangesNothing() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        let viewModel = scenario.viewModel
        let camera = scenario.camera
        await viewModel.recordButtonTapped()
        camera.whileStopping = {
            camera.whileStopping = nil
            await viewModel.recordButtonTapped()
            await viewModel.stopAnyway()
        }
        await viewModel.stopAnyway()
        #expect(camera.recordingsStopped == 1)
        #expect(scenario.takes.takes.count == 1)
        #expect(!viewModel.isRecording)
        #expect(!viewModel.isSavingTake)
    }

    // MARK: - VoiceOver's escape

    /// Escape (VoiceOver's two-finger Z) mid-take does nothing: the take keeps recording, and Stop is the way to end it.
    @Test func escapeMidTakeLeavesTheTakeRecording() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.appear()
        await viewModel.recordButtonTapped()
        #expect(viewModel.escape() == false, "the recorder doesn't close mid-take")
        #expect(viewModel.isRecording)
        #expect(scenario.camera.isRecording, "the camera still records")
        await viewModel.stopAnyway()
        #expect(scenario.takes.takes.count == 1)
    }

    /// Escape during the 3-2-1 cancels it before anything records, and leaves the recorder open.
    @Test func escapeDuringTheCountdownCancelsItAndRecordsNothing() async {
        let scenario = makeScenario(countdownTick: .milliseconds(20))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.appear()
        viewModel.session.camera.countdown = .three
        await viewModel.recordButtonTapped()
        #expect(viewModel.countdown == 3)
        #expect(viewModel.escape() == false, "the recorder stays open")
        #expect(viewModel.countdown == nil)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(scenario.camera.recordingsStarted == 0)
        #expect(!viewModel.isRecording)
        await viewModel.disappear()
    }

    /// With nothing recording, escape closes the recorder, as ✕ does.
    @Test func escapeWithNothingRecordingClosesTheRecorder() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(scenario.viewModel.escape())
        await scenario.viewModel.disappear()
    }

    // MARK: - Nothing recorded unseen

    /// Last take during the 3-2-1 (reachable with VoiceOver, Full Keyboard Access or Switch Control): its review opens and the countdown
    /// stops, so no take records hidden behind the review.
    @Test func lastTakeDuringTheCountdownStartsNoTakeBehindTheReview() async {
        let scenario = makeScenario(countdownTick: .milliseconds(20))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.appear()
        await viewModel.recordButtonTapped()
        await viewModel.stopAnyway()
        await viewModel.retake()
        viewModel.session.camera.countdown = .three
        await viewModel.recordButtonTapped()
        #expect(viewModel.countdown == 3)
        viewModel.openLastTake()
        #expect(viewModel.reviewingTake != nil, "Last take opens the review it names")
        await Wait.until { viewModel.countdown == nil }
        // Well past a countdown left running (three ticks of 20 ms).
        try? await Task.sleep(for: .milliseconds(300))
        #expect(scenario.camera.recordingsStarted == 1)
        #expect(!viewModel.isRecording)
        #expect(viewModel.reviewingTake != nil)
        await viewModel.disappear()
    }

    /// Last take while the camera is starting the take: nothing opens, so the take never records behind a review.
    @Test func lastTakeWhileTheTakeStartsOpensNothing() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.appear()
        await viewModel.recordButtonTapped()
        await viewModel.stopAnyway()
        await viewModel.retake()
        scenario.camera.whileStarting = { viewModel.openLastTake() }
        await viewModel.recordButtonTapped()
        #expect(viewModel.isRecording)
        #expect(viewModel.reviewingTake == nil, "the take records in sight")
        await viewModel.stopAnyway()
        #expect(scenario.takes.takes.count == 2)
    }

    /// A take started from the Remote with the countdown off closes the open sheet, as the countdown does: nothing changed in it mid-take
    /// is filed with the take.
    @Test func aTakeFromTheRemoteClosesAnOpenSheet() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await viewModel.appear()
        viewModel.sheet = .camera
        await viewModel.recordFromAnotherDevice()
        #expect(viewModel.isRecording)
        #expect(viewModel.sheet == nil)
        await viewModel.stopAnyway()
    }

    // MARK: - Ending on its own while stopping

    /// Play or pause from the Remote, a keyboard or a foot pedal while the take counts down (the creator walking to their spot presses the
    /// pedal to start the text) never cancels the take: recording stays on the red button, as from the Apple Watch.
    @Test func playFromTheRemoteOrAPedalDuringTheCountdownKeepsTheTake() async {
        let scenario = makeScenario(countdownTick: .milliseconds(20))
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.viewModel.session.camera.countdown = .three
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.viewModel.countdown != nil)
        scenario.viewModel.handle(.togglePlay)
        scenario.viewModel.handle(.pause)
        #expect(scenario.viewModel.countdown != nil, "the countdown goes on")
        await Wait.until { scenario.viewModel.isRecording }
        #expect(scenario.camera.recordingsStarted == 1)
        await scenario.viewModel.disappear()
    }

    @Test func aTakeThatEndsOnItsOwnAsStopComesIsFiledOnce() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        scenario.camera.endsByItselfWhileStopping = .interrupted
        await scenario.viewModel.stopAnyway()
        #expect(scenario.takes.takes.count == 1, "one recording, one take")
        #expect(scenario.repository.storedFiles.count == 1)
        #expect(scenario.toast.message == "Interrupted · Take saved")
        // Stopped before the script's end, it is a part: the camera stays (`stopsAsAPart`); else its review opens.
        let review = TakeContinuation.isEnabled ? nil : scenario.takes.takes.first?.id
        #expect(scenario.viewModel.reviewingTake?.id == review)
        #expect(!scenario.viewModel.isRecording)
    }

    // MARK: - Time in the background

    @Test func aTakeHoldsBackgroundTimeUntilItIsFiled() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        #expect(!scenario.grace.isHeld)
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.grace.isHeld, "going to the background mid-take, Cue must still hear that it ended, and file it")
        await scenario.viewModel.stopAnyway()
        #expect(!scenario.grace.isHeld)
        #expect(scenario.grace.begun == 1 && scenario.grace.ended == 1)
        #expect(scenario.takes.takes.count == 1)
    }

    @Test func aTakeTheBackgroundEndedIsFiledAndGivesTheTimeBack() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        // Going to the background interrupts the capture session: the movie output ends the take, its file finished.
        let clip = RecordedClip(url: URL.temporaryDirectory.appending(path: "away-\(UUID().uuidString).mov"), duration: 9)
        scenario.camera.onRecordingEnded?(clip, .interrupted)
        #expect(scenario.takes.takes.count == 1)
        #expect(scenario.toast.message == "Interrupted · Take saved")
        #expect(!scenario.grace.isHeld)
    }

    @Test func aTakeThatFailsToStartHoldsNoBackgroundTime() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        scenario.camera.failsToRecord = true
        await scenario.viewModel.recordButtonTapped()
        #expect(scenario.grace.begun == 0)
        #expect(!scenario.viewModel.isRecording)
    }

    // MARK: - A library that can't take the file in

    @Test func aTakeTheLibraryCantStoreKeepsItsFileAndSaysSo() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let url = URL.temporaryDirectory.appending(path: "\(TakeRecovery.prefix)\(UUID().uuidString).mov")
        try Data("a recording".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        scenario.camera.clipURL = url
        scenario.repository.failsToStore = true
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        await scenario.viewModel.stopAnyway()
        #expect(scenario.takes.takes.isEmpty)
        #expect(scenario.toast.message == "The take couldn't be saved")
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)), "the recording is still there for the next launch")
        #expect(!scenario.grace.isHeld)
    }

    /// The iPhone full: the library can't be written, the recording goes back where the camera left it and comes back at a launch with room
    /// (`TakeRecovery`). The toast says so, not that the take is lost.
    @Test func aTakeTheFullIPhoneCantSaveSaysItComesBack() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let url = URL.temporaryDirectory.appending(path: "\(TakeRecovery.prefix)\(UUID().uuidString).mov")
        try Data("a recording".utf8).write(to: url)
        defer {
            try? FileManager.default.removeItem(at: url)
            TakeRecoveryNote.remove(for: url)
        }
        scenario.camera.clipURL = url
        scenario.repository.failsToSave = true
        await scenario.viewModel.appear()
        await scenario.viewModel.recordButtonTapped()
        await scenario.viewModel.stopAnyway()
        #expect(scenario.takes.takes.isEmpty)
        #expect(scenario.toast.message == "Storage full · The take comes back when there’s room")
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }
}
