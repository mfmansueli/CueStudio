//
//  PrompterViewModelVoiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Voice Following's timing in the prompter: the level of each buffer as it arrives, one
/// recognition kept across Selfie ⇄ Studio, the state while a model gets ready, and the text
/// running a little ahead of the words while the creator speaks.
@MainActor
@Suite("PrompterViewModel Voice Following")
struct PrompterViewModelVoiceTests {
    /// The prompter's clock, moved by the test.
    private final class TestClock {
        var now: TimeInterval = 100
    }

    private struct Scenario {
        let viewModel: PrompterViewModel
        let camera: FakeCamera
        let audio: FakeAudioMeter
        let speech: FakeSpeechTranscriber
        let preferences: PreferencesService
        let languages: LanguageService
        let clock: TestClock
        let toast: ToastService
        let defaults: TestDefaults
    }

    /// A two-paragraph script laid out as two lines each, 50 pt apart, with Voice Following on.
    private func makeScenario(
        mode: PrompterMode = .studio, retry: Duration = .seconds(5), prepare: (FakeSpeechTranscriber) -> Void = { _ in }
    ) -> Scenario {
        let defaults = TestDefaults()
        let script = TestData.script(text: "One two three four.\nFive six seven eight.")
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        preferences.prompter.scrollMode = .voice
        let camera = FakeCamera()
        // Studio with no camera (a Mac, no permission) listens through the meter, as before it recorded.
        if mode == .studio { camera.status = .unavailable }
        let audio = FakeAudioMeter()
        let speech = FakeSpeechTranscriber()
        prepare(speech)
        let languages = TestData.languages(defaults: defaults.defaults)
        let clock = TestClock()
        let toast = ToastService()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: mode),
            library: library, takes: TakeLibraryService(repository: FakeTakeRepository()), preferences: preferences,
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(),
            camera: camera, audio: audio, microphones: FakeMicrophones(), speech: speech, languages: languages,
            remote: RemoteControlService(transport: FakeRemoteTransport()), toast: toast, clock: { clock.now },
            speechRestartDelay: .milliseconds(20), speechRetryInterval: retry
        )
        let lineHeight = viewModel.lineHeight
        viewModel.updateLayout(contentHeight: 150 + 2 * lineHeight)
        viewModel.updateParagraphFrame(0..<(2 * lineHeight), at: 0)
        viewModel.updateParagraphFrame(150..<(150 + 2 * lineHeight), at: 1)
        return Scenario(
            viewModel: viewModel, camera: camera, audio: audio, speech: speech, preferences: preferences,
            languages: languages, clock: clock, toast: toast, defaults: defaults
        )
    }

    private func startListening(_ scenario: Scenario) async {
        await scenario.viewModel.appear()
        await Wait.until { scenario.viewModel.followsSpeech }
    }

    private func settle(_ yields: Int = 50) async {
        for _ in 0..<yields { await Task.yield() }
    }

    /// A microphone buffer at `level` dBFS arriving now, through this mode's microphone.
    private func hear(_ scenario: Scenario, _ level: Float, duration: TimeInterval = 1.0 / 60) async {
        switch scenario.viewModel.mode {
        case .selfie: scenario.camera.hear(level: level, at: scenario.clock.now, duration: duration)
        case .studio: scenario.audio.hear(level: level, at: scenario.clock.now, duration: duration)
        }
        await settle(5)
    }

    /// Display frames for `seconds`, with a microphone buffer each frame: at `level`, or a quiet
    /// room.
    private func run(_ scenario: Scenario, for seconds: Double, level: Float = -70) async {
        for _ in 0..<Int((seconds * 60).rounded()) {
            scenario.clock.now += 1.0 / 60
            await hear(scenario, level)
            scenario.viewModel.advance(by: 1.0 / 60)
        }
    }

    /// The room heard for a moment, as it is by the time anyone reads.
    private func learnTheRoom(_ scenario: Scenario) async {
        await run(scenario, for: 0.6)
    }

    // MARK: - Level as it arrives

    @Test(arguments: [PrompterMode.selfie, .studio])
    func theIndicatorLightsAsTheVoiceArrives(mode: PrompterMode) async {
        let scenario = makeScenario(mode: mode)
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        await learnTheRoom(scenario)
        #expect(!scenario.viewModel.isVoiceActive)
        await hear(scenario, -20, duration: 0.05)
        #expect(scenario.viewModel.isVoiceActive)
        #expect(scenario.viewModel.voiceLevel > 0.5)
        #expect(scenario.viewModel.voiceMetrics.onsetToIndicator.count == 1)
        await scenario.viewModel.disappear()
        #expect(scenario.camera.levelHandler == nil)
        #expect(scenario.audio.levelHandler == nil)
    }

    /// A fan louder than the usual threshold: once the room is learned, it's not a voice.
    @Test func steadyRoomNoiseStopsCountingAsSpeech() async {
        let scenario = makeScenario(mode: .selfie)
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        scenario.viewModel.play()
        await run(scenario, for: 4, level: -36)
        #expect(!scenario.viewModel.isVoiceActive)
        #expect(scenario.viewModel.engine.offset == 0)
        await run(scenario, for: 0.1, level: -15)
        #expect(scenario.viewModel.isVoiceActive)
        await scenario.viewModel.disappear()
    }

    // MARK: - Recognition that stops by itself

    /// The system took the audio for a moment, or a model was unloaded: following picks up again instead of
    /// staying on the level for the rest of the reading.
    @Test func recognitionThatEndsByItselfStartsAgainAndFollowsOn() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        #expect(scenario.speech.startCount == 1)
        scenario.speech.endOnItsOwn()
        await Wait.until { !scenario.viewModel.followsSpeech }
        #expect(!scenario.viewModel.followsSpeech)
        await Wait.until { scenario.speech.startCount == 2 && scenario.viewModel.followsSpeech }
        #expect(scenario.speech.startCount == 2)
        #expect(scenario.viewModel.followsSpeech)
        await scenario.viewModel.disappear()
    }

    /// A16: after a call or Siri, a few quick restarts, then "Voice Following paused" said once and a try every few seconds, so the words
    /// are followed again by themselves instead of the rest of the session on the level.
    @Test func aRecognizerThatKeepsStoppingSaysSoAndKeepsTrying() async {
        let scenario = makeScenario(mode: .studio, retry: .milliseconds(600))
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        // Three restarts in a row, each one a moment after the recognizer stopped...
        for attempt in 1...3 {
            scenario.speech.endOnItsOwn()
            await Wait.until { scenario.speech.startCount == attempt + 1 && scenario.viewModel.followsSpeech }
            #expect(scenario.speech.startCount == attempt + 1)
        }
        // ...then it says so, scrolls while the creator talks, and tries again a little later.
        scenario.speech.endOnItsOwn()
        await Wait.until { !scenario.viewModel.followsSpeech }
        #expect(scenario.toast.message == String(localized: "Voice Following paused · Scrolling while you talk"))
        #expect(scenario.viewModel.voiceFollowStatus == .scrollsWhileTalking)
        await Wait.until { scenario.speech.startCount == 5 && scenario.viewModel.followsSpeech }
        #expect(scenario.speech.startCount == 5)
        #expect(scenario.viewModel.followsSpeech)
        await scenario.viewModel.disappear()
    }

    /// A16: back in Cue after the call, it listens again at once rather than waiting for the next try.
    @Test func comingBackToCueListensAgainAtOnce() async {
        let scenario = makeScenario(mode: .studio, retry: .seconds(120))
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        for attempt in 1...4 {
            scenario.speech.endOnItsOwn()
            if attempt < 4 { await Wait.until { scenario.speech.startCount == attempt + 1 && scenario.viewModel.followsSpeech } }
        }
        await Wait.until { !scenario.viewModel.followsSpeech }
        scenario.viewModel.sceneChanged(isActive: true)
        await Wait.until { scenario.speech.startCount == 5 && scenario.viewModel.followsSpeech }
        #expect(scenario.speech.startCount == 5)
        #expect(scenario.viewModel.followsSpeech)
        await scenario.viewModel.disappear()
    }

    /// Stopping on purpose is not "ended by itself": nothing starts behind the creator's back.
    @Test func leavingTheScreenDoesNotRestartRecognition() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        await scenario.viewModel.disappear()
        // Nothing to wait for: the claim is that it never starts again.
        try? await Task.sleep(for: .milliseconds(500))
        #expect(scenario.speech.startCount == 1)
    }

    /// ✕ while the camera is still starting: once the camera is up, the recorder that closed starts no recognition and keeps no
    /// microphone, so it never fights the next recorder for the recognizer they share.
    /// Captions, made in the review's Quick edit, need the recognizers this would hold: with the recorder still listening behind a first
    /// video's review they failed in every language ("Maximum number of recognizers reached").
    @Test func nothingListensBehindATakesReviewAndTheRecorderListensAgainAfterIt() async {
        let scenario = makeScenario(mode: .selfie)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        await viewModel.recordButtonTapped()
        await Wait.until { viewModel.isRecording }
        #expect(viewModel.followsSpeech)
        let (started, stopped) = (scenario.speech.startCount, scenario.speech.stopCount)
        await viewModel.stopRecording()
        // Stopped inside the script, the take is a part and the camera stays: its review is a tap away.
        if viewModel.reviewingTake == nil { viewModel.openLastTake() }
        #expect(viewModel.reviewingTake != nil)
        #expect(scenario.speech.stopCount > stopped)
        #expect(!viewModel.followsSpeech)
        // What turns it on in the recorder doesn't behind the review.
        viewModel.updateVoiceMonitoring()
        viewModel.startSpeechIfNeeded()
        viewModel.resumeSpeechIfStopped()
        await settle()
        #expect(scenario.speech.startCount == started)

        await viewModel.retake()
        await Wait.until { viewModel.followsSpeech }
        #expect(scenario.speech.startCount == started + 1)

        // The last take, opened from the recorder: the same.
        viewModel.openLastTake()
        #expect(viewModel.reviewingTake != nil && !viewModel.followsSpeech)
        await settle()
        #expect(scenario.speech.startCount == started + 1)
    }

    @Test func closingWhileTheCameraStartsLeavesNothingListening() async {
        let scenario = makeScenario(mode: .selfie)
        defer { scenario.defaults.tearDown() }
        scenario.camera.holdsStart = true
        let opening = Task { await scenario.viewModel.appear() }
        // Recognition gets ready while the camera starts, and listens before the camera is up.
        await Wait.until { scenario.camera.startCount == 1 && scenario.viewModel.followsSpeech }
        await scenario.viewModel.disappear()
        let startsAtLeaving = scenario.speech.startCount
        scenario.camera.finishStarting()
        await opening.value
        await settle()
        #expect(scenario.speech.startCount == startsAtLeaving, "no recognition starts after the recorder closed")
        #expect(scenario.camera.audioHandler == nil)
        #expect(scenario.camera.levelHandler == nil)
        #expect(!scenario.viewModel.followsSpeech)
    }

    // MARK: - One recognition per script

    @Test func switchingSelfieAndStudioKeepsListening() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        #expect(scenario.audio.audioHandler != nil)
        await scenario.viewModel.switchMode(to: .selfie)
        #expect(scenario.speech.startCount == 1)
        #expect(scenario.viewModel.followsSpeech)
        #expect(scenario.camera.audioHandler != nil)
        #expect(scenario.audio.audioHandler == nil)
        #expect(scenario.camera.levelHandler != nil)
        #expect(scenario.audio.levelHandler == nil)
        // Still following: the words land where they did before the switch.
        scenario.viewModel.play()
        scenario.speech.say("one two three four")
        await settle()
        await run(scenario, for: 5)
        #expect(scenario.viewModel.engine.offset == 150)
        await scenario.viewModel.disappear()
    }

    /// The second paragraph's frames for a layout that starts it at `top`, as the mode just entered reports them.
    private func layOut(_ viewModel: PrompterViewModel, secondParagraphAt top: Double) {
        let lineHeight = viewModel.lineHeight
        viewModel.updateLayout(contentHeight: top + 2 * lineHeight)
        viewModel.updateParagraphFrame(0..<(2 * lineHeight), at: 0)
        viewModel.updateParagraphFrame(top..<(top + 2 * lineHeight), at: 1)
        viewModel.updateLayout(contentHeight: top + 2 * lineHeight)
    }

    @Test func eachModeKeepsItsOwnPlace() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        // Studio: "Five" (the second paragraph) is on the guide.
        viewModel.drag(by: -150)
        #expect(viewModel.engine.offset == 150)
        // Selfie has not been visited: it starts at the top, whatever Studio did.
        await viewModel.switchMode(to: .selfie)
        layOut(viewModel, secondParagraphAt: 100)
        #expect(viewModel.engine.offset == 0)
        // Selfie reads on to its own second paragraph.
        viewModel.drag(by: -100)
        #expect(viewModel.engine.offset == 100)
        // Back in Studio, where it was left: 150 in Studio's layout, not Selfie's 100.
        await viewModel.switchMode(to: .studio)
        layOut(viewModel, secondParagraphAt: 150)
        #expect(viewModel.engine.offset == 150)
        // And Selfie is where Selfie was left.
        await viewModel.switchMode(to: .selfie)
        layOut(viewModel, secondParagraphAt: 100)
        #expect(viewModel.engine.offset == 100)
        await viewModel.disappear()
    }

    @Test func followingContinuesFromTheModesOwnPlace() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        viewModel.drag(by: -150)
        await viewModel.switchMode(to: .selfie)
        layOut(viewModel, secondParagraphAt: 100)
        // Selfie starts at the top: the words of the first line move it there, not to Studio's place.
        viewModel.play()
        scenario.speech.say("one two three four")
        await settle()
        await run(scenario, for: 5)
        #expect(viewModel.engine.offset == 100)
        await viewModel.disappear()
    }

    @Test func wordsReadInTheOtherModeDontPullTheTextThere() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        // Studio read through the second paragraph.
        viewModel.play()
        scenario.speech.say("one two three four five six seven eight")
        await settle()
        await run(scenario, for: 5)
        let before = scenario.speech.discardCount
        // Selfie starts at the top, with a fresh transcript: the recognizer is told to start over.
        await viewModel.switchMode(to: .selfie)
        layOut(viewModel, secondParagraphAt: 100)
        #expect(scenario.speech.discardCount == before + 1)
        #expect(viewModel.engine.offset == 0)
        await viewModel.disappear()
    }

    @Test func backToTheTopStartsTheTranscriptOver() async {
        let scenario = makeScenario(mode: .selfie)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        viewModel.play()
        scenario.speech.say("one two three four five six")
        await settle()
        await run(scenario, for: 5)
        #expect(viewModel.engine.offset > 0)
        // Rewinding while it plays: the words just heard must not match where they were read.
        let before = scenario.speech.discardCount
        viewModel.rewind()
        #expect(viewModel.engine.offset == 0)
        #expect(scenario.speech.discardCount == before + 1)
        viewModel.play()
        await run(scenario, for: 2)
        #expect(viewModel.engine.offset == 0)
        await viewModel.disappear()
    }

    @Test func aScrollAfterTheSwapIsNotPutBack() async {
        let scenario = makeScenario(mode: .studio)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        viewModel.drag(by: -150)
        await viewModel.switchMode(to: .selfie)
        viewModel.drag(by: -30)
        layOut(viewModel, secondParagraphAt: 100)
        #expect(viewModel.engine.offset != 0)
        await viewModel.disappear()
    }

    /// The first layout of the first-use settings measures the text 18 points above its own top (`PrompterFirstLayoutUITests`): a finger
    /// that brings the text back to the top still listens from the first word, so the first words heard move it on at once.
    @Test func aDragBackToTheTopListensFromTheFirstWordWhenTheMeasureIsShifted() async {
        let scenario = makeScenario(mode: .selfie)
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        await startListening(scenario)
        let lineHeight = viewModel.lineHeight
        viewModel.updateParagraphFrame(-18..<(2 * lineHeight - 18), at: 0)
        viewModel.updateParagraphFrame(132..<(132 + 2 * lineHeight), at: 1)
        viewModel.drag(by: -150)
        viewModel.drag(by: 150)
        #expect(viewModel.engine.offset == 0)
        #expect(viewModel.speechTracker.position == 0)
        #expect(viewModel.speechTarget == 0)
        await viewModel.disappear()
    }

    @Test func anotherLanguageStartsListeningAgain() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        scenario.languages.voiceFollowingLanguage = .portugueseBrazil
        scenario.viewModel.scrollModeChanged()
        await Wait.until { scenario.speech.startCount == 2 }
        #expect(scenario.speech.requests.last == .language(.portugueseBrazil))
        await scenario.viewModel.disappear()
    }

    // MARK: - Getting ready

    @Test func aDownloadIsShownUntilItListens() async {
        let scenario = makeScenario { speech in
            speech.holdsStart = true
            speech.preparationSteps = [.preparing, .downloading(.english, progress: 0.4)]
        }
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await Wait.until { scenario.speech.startCount == 1 }
        await settle()
        #expect(scenario.viewModel.voiceFollowStatus == .downloading(.english, progress: 0.4))
        #expect(!scenario.viewModel.followsSpeech)
        scenario.speech.finishPreparing()
        await Wait.until { scenario.viewModel.followsSpeech }
        #expect(scenario.viewModel.voiceFollowStatus == .followingWords)
        #expect(scenario.viewModel.voiceMetrics.downloaded)
        #expect(scenario.viewModel.voiceMetrics.startup != nil)
        await scenario.viewModel.disappear()
    }

    /// The model loads while the camera starts: recognition starts before anything else waits.
    @Test func recognitionStartsGettingReadyRightAway() async {
        let scenario = makeScenario(mode: .selfie) { $0.holdsStart = true }
        defer { scenario.defaults.tearDown() }
        let opening = Task { await scenario.viewModel.appear() }
        await Wait.until { scenario.speech.startCount == 1 }
        #expect(scenario.speech.startCount == 1)
        #expect(scenario.viewModel.voiceFollowStatus == .preparing)
        scenario.speech.finishPreparing()
        await opening.value
        await scenario.viewModel.disappear()
    }

    /// A language this iPhone can't recognize: the session reads Steady (nothing pretends to follow the voice) and the saved mode stays.
    @Test func anUnavailableLanguageReadsSteadyForTheSession() async {
        let scenario = makeScenario { $0.unavailable = .unsupported(.thai) }
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        await Wait.until { scenario.viewModel.session.prompter.scrollMode == .steady }
        #expect(scenario.viewModel.session.prompter.scrollMode == .steady)
        scenario.viewModel.play()
        await run(scenario, for: 0.5)
        #expect(scenario.viewModel.engine.offset > 0, "Steady moves without a voice")
        await scenario.viewModel.disappear()
        #expect(scenario.preferences.prompter.scrollMode == .voice)
    }

    // MARK: - Waiting for the voice

    /// Starting playback, the time passing and the room's quiet never move the line: it waits at the first word for as long as the creator
    /// is silent.
    @Test func aLongSilenceAfterPlayKeepsTheLineStill() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        await learnTheRoom(scenario)
        scenario.viewModel.play()
        await run(scenario, for: 8)
        #expect(scenario.viewModel.engine.offset == 0)
        #expect(scenario.viewModel.isPlaying)
        await scenario.viewModel.disappear()
    }

    /// A fan, a click every second and a cough: none is a word, so the line doesn't move (before, the lead ran the text up to half a line
    /// ahead on each loud moment).
    @Test func backgroundNoiseAndSpikesDontMoveTheLineBeforeTheFirstWord() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        await run(scenario, for: 0.6, level: -45)
        scenario.viewModel.play()
        for _ in 0..<5 {
            await run(scenario, for: 0.1, level: -15)
            await run(scenario, for: 0.9, level: -45)
        }
        await run(scenario, for: 0.4, level: -18)
        await run(scenario, for: 1, level: -45)
        #expect(scenario.viewModel.engine.offset == 0)
        await scenario.viewModel.disappear()
    }

    /// The creator waits, then reads: the line starts with the first word recognized, however late it comes, and glides there.
    @Test func aLateFirstWordStartsTheLineThenAndGlides() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        await learnTheRoom(scenario)
        let viewModel = scenario.viewModel
        viewModel.play()
        await run(scenario, for: 5)
        #expect(viewModel.engine.offset == 0)
        scenario.speech.say("one two")
        await settle()
        var previous = viewModel.engine.offset
        var largestStep = 0.0
        for _ in 0..<60 {
            scenario.clock.now += 1.0 / 60
            await hear(scenario, -20)
            viewModel.advance(by: 1.0 / 60)
            largestStep = max(largestStep, viewModel.engine.offset - previous)
            previous = viewModel.engine.offset
        }
        #expect(viewModel.engine.offset > 0)
        #expect(largestStep < viewModel.lineHeight * 0.25, "a glide, not a jump: \(largestStep)")
        await viewModel.disappear()
    }

    /// Words said while the text stands still (counting in, before play) don't move it when it starts: it would jump to them.
    @Test func wordsHeardBeforePlayDontMoveTheLine() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        await learnTheRoom(scenario)
        let before = scenario.speech.discardCount
        scenario.speech.say("one two three four")
        await settle()
        scenario.viewModel.play()
        #expect(scenario.speech.discardCount == before + 1, "play starts the transcript over")
        await run(scenario, for: 3)
        #expect(scenario.viewModel.engine.offset == 0)
        await scenario.viewModel.disappear()
    }

    /// Without word recognition yet (its model still getting ready) the text moves while the creator talks, but a spike doesn't start
    /// it: only a voice does.
    @Test func withoutWordsASpikeWaitsAndAVoiceStartsTheText() async {
        let scenario = makeScenario { $0.holdsStart = true }
        defer { scenario.defaults.tearDown() }
        let opening = Task { await scenario.viewModel.appear() }
        await Wait.until { scenario.speech.startCount == 1 }
        await learnTheRoom(scenario)
        scenario.viewModel.play()
        await run(scenario, for: 3)
        for _ in 0..<3 {
            await run(scenario, for: 0.08, level: -15)
            await run(scenario, for: 0.9)
        }
        #expect(scenario.viewModel.engine.offset == 0)
        await run(scenario, for: 0.6, level: -20)
        #expect(scenario.viewModel.engine.offset > 0)
        scenario.speech.finishPreparing()
        await opening.value
        await scenario.viewModel.disappear()
    }

    // MARK: - Running ahead of the words

    /// Word by word, the text also moves while the voice goes on, a little past the last word
    /// recognized and never more than half a line.
    @Test func speakingRunsTheTextALittleAheadOfTheWords() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        let viewModel = scenario.viewModel
        viewModel.play()
        scenario.speech.say("one two")
        await settle()
        await run(scenario, for: 2)
        let confirmed = viewModel.engine.offset
        #expect(confirmed > 0)
        await run(scenario, for: 2, level: -20)
        #expect(viewModel.engine.offset > confirmed + 1)
        #expect(viewModel.engine.offset <= confirmed + viewModel.lineHeight * 0.5 + 0.5)
        await viewModel.disappear()
    }

    @Test func aPauseHoldsTheText() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        let viewModel = scenario.viewModel
        viewModel.play()
        scenario.speech.say("one two")
        await settle()
        await learnTheRoom(scenario)
        await run(scenario, for: 0.3, level: -20)
        await run(scenario, for: 2, level: -70)
        let held = viewModel.engine.offset
        await run(scenario, for: 2, level: -70)
        #expect(viewModel.engine.offset == held)
        await viewModel.disappear()
    }

    /// However long the creator talks, only the last word heard ends the script.
    @Test func theLeadNeverEndsTheScript() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        let viewModel = scenario.viewModel
        viewModel.play()
        scenario.speech.say("one two three four five six seven")
        await settle()
        await learnTheRoom(scenario)
        await run(scenario, for: 3, level: -20)
        #expect(!viewModel.engine.isAtEnd)
        #expect(viewModel.isPlaying)
        scenario.speech.say("one two three four five six seven eight")
        await settle()
        await run(scenario, for: 3, level: -20)
        #expect(viewModel.engine.isAtEnd)
        await viewModel.disappear()
    }

    @Test func noLeadWaitsForEveryWord() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        await startListening(scenario)
        let viewModel = scenario.viewModel
        viewModel.maximumSpeechLead = 0
        viewModel.play()
        scenario.speech.say("one two")
        await settle()
        await run(scenario, for: 2)
        let confirmed = viewModel.engine.offset
        await run(scenario, for: 2, level: -20)
        #expect(viewModel.engine.offset == confirmed)
        await viewModel.disappear()
    }
}
