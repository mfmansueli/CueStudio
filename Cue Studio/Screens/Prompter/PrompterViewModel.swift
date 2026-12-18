//
//  PrompterViewModel.swift
//  Cue Studio
//

import Accessibility
import Foundation

/// Everything that happens while the prompter is open: scrolling, the camera, recording and the
/// hand-off to take review. Reads and changes settings through `session` (the Creator Setup, the
/// platform recommendation the creator accepted and this take's changes), never the stored
/// defaults directly.
@MainActor
@Observable
final class PrompterViewModel {
    private(set) var scriptID: UUID?
    /// The network picked on the recorder's chip for this session (`platform`); nil follows the script's, or the default.
    var chosenPlatform: Platform?
    /// The network the recorder was opened for (a Retake of a video recorded for Reels records for Reels, `PrompterLaunch.platform`).
    private let launchPlatform: Platform?
    private(set) var mode: PrompterMode
    /// Settable from the view model's extensions (`reanchorToReadingWord`); views only read it.
    var engine = PrompterScrollEngine()
    private(set) var isPlaying = false

    // MARK: Recording state
    private(set) var isRecording = false
    /// The take's seconds, from the recording clock (`startRecordingClock`; tests set it).
    var recordingSeconds = 0 { didSet { noteCoverage(); noteRecordingSecond() } }
    private(set) var countdown: Int?
    var reviewStartsWithPick = false
    private(set) var showsStopWarning = false
    /// The compact recording bar and the whole one a tap brings back.
    let bar = RecordingBarState()

    // MARK: Voice follow (set by PrompterViewModel+VoiceFollow, so their setters are internal)
    var isVoiceActive = false
    /// 0...1, for the live mic indicator.
    var voiceLevel: Double = 0
    /// True while speech recognition follows the reading word by word. Without it (no model for
    /// the language, or still downloading), Voice follow scrolls at the set speed while it hears
    /// speech.
    var followsSpeech = false
    /// The language recognition listens in while `followsSpeech`.
    var listeningLanguage: CueLanguage?
    /// Why the practice can't follow the words in this language here (its line under the box says it
    /// scrolls while the creator talks). A session reads Steady instead. Never replaced by another language.
    var speechUnavailable: SpeechUnavailableReason?
    /// What recognition waits for before it can follow the words: its model loading, or
    /// downloading. Nil once it listens, or when it can't.
    var speechPreparation: SpeechPreparation?
    /// How quickly the text catches up with the words heard.
    var voiceGlide = VoiceGlide()
    /// How far, in words, the text may run ahead of the last word recognized while the creator
    /// speaks (0 waits for every word).
    var maximumSpeechLead: Double {
        get { speechLead.maximumWords }
        set { speechLead.maximumWords = newValue }
    }
    /// This session's Voice Following timings, for tuning (see `VoiceFollowMetrics`).
    var voiceMetrics = VoiceFollowMetrics()

    // MARK: Presentation
    var sheet: PrompterSheet? {
        didSet {
            if oldValue == nil, sheet != nil { sheetCeiling = textWindowBottom }
        }
    }
    /// Bottom of the Selfie text window when the open sheet appeared: sheets stop below it so the
    /// script stays in sight. Kept while the sheet is open, so changing the layout in Display
    /// doesn't move the sheet under the finger.
    private(set) var sheetCeiling: CGFloat?
    /// The take whose review covers the recorder: Voice Following doesn't listen behind it (`updateVoiceMonitoring`).
    var reviewingTake: Take? { didSet { if oldValue == nil, reviewingTake != nil { reviewOpened() } } }
    /// The take's review holds work that leaving it would drop (an export, the share sheet, the editor): a take asked for from the Apple
    /// Watch or Remote waits for it (`recordFromAnotherDevice`).
    var reviewHoldsWork = false
    /// True when the prompter opened straight on a take (from the Takes tab).
    private(set) var openedOnReview: Bool
    /// The take being edited, when this recorder is open over its editor for one more clip, and where that clip goes (`+ForEdit`).
    let editedTakeID: UUID?
    @ObservationIgnored var onClipForEdit: ((Take) -> Void)?
    /// The first flight's practice run: nothing is recorded (it ends in `leavePractice()`, in `PrompterViewModel+Practice`).
    var isPractice: Bool
    /// Where the practice run is (waiting, counting in, reading, done); moved only by `PrompterViewModel+Practice`.
    var practiceStage = PracticeStage.idle
    var practiceTask: Task<Void, Never>?
    /// The session set the scrolling mode itself (the practice's Voice Following, or Steady because the voice can't be followed here): the
    /// creator didn't pick it, so it isn't remembered for the next session. Picking a mode clears it.
    var sessionChoseScrollMode = false

    // MARK: Selfie layout (see PrompterViewModel+Layout)
    /// What the Selfie screen measured on this device.
    var screenMetrics = SelfieScreenMetrics()
    /// Where Studio's text is on screen (global), so a sheet over it stops under the reading line.
    var studioTextFrame: CGRect?

    /// This recording's setup. Views read and bind `session.camera` / `session.prompter`.
    let session: SessionSetupService

    let library: ScriptLibraryService
    let takes: TakeLibraryService
    private let profile: CreatorProfileService
    let rules: PlatformRulesService
    let camera: CameraControlling
    let audio: AudioLevelMetering
    let microphones: MicrophoneListing
    let speech: SpeechTranscribing
    let languages: LanguageService
    let remote: RemoteControlService
    /// The Apple Watch companion, when the app has one running (`PrompterViewModel+Watch`).
    let watch: WatchLinkService?
    // The watch's state below is internal for PrompterViewModel+Watch.
    /// The last watch command whose effect has happened, named in what the watch is told so it stops waiting.
    var watchAnswer: UUID?
    /// How the last take asked from anywhere ended, until the next command: what the watch shows after the take.
    var watchOutcome: WatchTakeOutcome?
    /// The watch asked for a rehearsal: the script plays without recording.
    var watchRehearsing = false
    /// When the take started, so the watch counts its time.
    private(set) var recordingStartedAt: Date?
    /// Between End and the take in the library.
    private(set) var isSavingTake = false
    /// Between Record (or the countdown's end) and the camera recording: another Record then (a second tap, the watch, the remote) would
    /// start the take twice, its clock counting two seconds a second.
    private(set) var isStartingTake = false
    let toast: ToastService
    /// Whether the microphone was refused (the practice then reads at a steady pace).
    let microphone: MicrophoneAccess
    /// Bytes free on the iPhone, read when the recorder opens and after each take (`storageNotice`).
    private let freeSpace: () -> Int64?
    private(set) var freeBytes: Int64?

    private var driver: DisplayLinkDriver?
    private var countdownTask: Task<Void, Never>?
    private var recordingClock: Task<Void, Never>?
    private var autoStopTask: Task<Void, Never>?
    /// Asks iOS for time in the background, returning what gives it back. A take holds it from its start until it is filed:
    /// an app iOS has suspended never hears that the recording ended (going to the background ends it), so swiped away
    /// then, the take would never reach the library.
    private let recordingGrace: @MainActor () -> @MainActor () -> Void
    private var endRecordingGrace: (@MainActor () -> Void)?
    /// The prompter is off screen (`disappear`): a take whose start was still under way then is filed at once, and Voice Following
    /// (`PrompterViewModel+VoiceFollow`) starts nothing more.
    private(set) var hasLeft = false
    // Voice Following's state below is internal for PrompterViewModel+VoiceFollow, which reads and writes it.
    var levelTask: Task<Void, Never>?
    var speechTask: Task<Void, Never>?
    /// What the running recognition listens for. Another script or language starts a new one;
    /// switching between Selfie and Studio keeps it.
    var speechSession: SpeechSession?
    /// Bumped whenever recognition stops, so what a stopped start still reports is ignored.
    var speechGeneration = 0
    /// Times in a row recognition ended on its own and was started again (`restartSpeech`).
    var speechRestarts = 0
    static let maximumSpeechRestarts = 3
    /// After the quick restarts, how often recognition is tried again while Voice Following is on (a call, Siri).
    let speechRetryInterval: Duration
    /// The formats already said to differ from the one asked for (`tellIfFormatDiffers`).
    @ObservationIgnored var toldFormats: Set<String> = []
    /// How long recognition that ended by itself waits before it starts again.
    let speechRestartDelay: Duration
    /// How long each number of the recording countdown stays (a second; shorter in tests).
    let countdownTick: Duration
    var transcription: SpeechTranscription?
    var voiceGate = VoiceFollowGate()
    @ObservationIgnored var speechLead = SpeechLead()
    /// Since the text last began to play: a word was recognized (`followsSpeech`), and the voice really started (the level, when the words
    /// can't be followed). Until then the text stays where it is: counting in, starting, getting ready, a noise or the time passing never
    /// move it.
    var heardFirstWord = false
    var speechOnset = SpeechOnset()
    /// A finger is on the text while it plays (`drag(by:)`), and when Steady goes on after ⤒ or the finger (`goOnPlayingFromHere`).
    @ObservationIgnored var fingerOnText = false
    @ObservationIgnored var resumesAt: TimeInterval = 0
    /// The creator speaks while the text waits mid-take: the card asks for ▶ (`PausedSpeechHint`).
    @ObservationIgnored var pausedSpeech = PausedSpeechHint()
    var showsPausedHint = false
    /// When the level meter last changed, so it redraws at most `levelInterval` apart.
    var levelShownAt: TimeInterval = 0
    var scriptWords = ScriptWords(text: "")
    @ObservationIgnored var speechTracker = ScriptSpeechTracker(words: [])
    /// Vertical extent of each paragraph in the text, for placing words on the guide.
    private(set) var paragraphFrames: [Range<Double>] = []
    // Where the text waits and what the take being recorded reads, for PrompterViewModel+Continuation.
    /// Where each mode was left (see `putBackPlace(of:)`).
    var readingPlaces: [PrompterMode: PlaceLeft] = [:]
    /// The word the text was put at, kept on the guide until it moves. Read by no view: putting it back never redraws the screen by itself.
    @ObservationIgnored var layoutAnchor: LayoutAnchor?
    /// Why the text waits inside the script; nil at the top, once it moved, and where the creator put it.
    var placedText: PlacedText?
    /// The creator moved the text since Cue last put it somewhere: their place stays, whatever happens to the takes.
    @ObservationIgnored var textWasMoved = false
    /// The next take is a Retake, of a take of this video (`retakenVideo`; nil in Freestyle).
    @ObservationIgnored var isRetake = false
    @ObservationIgnored var retakenVideo: UUID?
    /// The take "Redo this part" redoes: the next take stands for it (`TakePart.redoes`) while it is still a Retake.
    @ObservationIgnored var redoneTake: UUID?
    /// "New video" from ⤒, or the video a part was asked for in (`PrompterLaunch.video`): this session's takes go in it (`recordingVideo`).
    @ObservationIgnored var startedVideo: UUID?
    /// A part still to record that the creator asked for (`recordPart(at:)`): the text waits there until a take starts.
    @ObservationIgnored var askedPart: ScriptPlace?
    /// Play without recording in Selfie: where the rehearsal started, and how the text waited there (`noteRehearsalStart`).
    @ObservationIgnored var rehearsal: (start: ScriptPlace, placed: PlacedText?, wasMoved: Bool)?
    @ObservationIgnored var takeReading: TakeReading?
    @ObservationIgnored var takePart: TakePart?
    /// The note written next to the recording (`TakeRecoveryNote`), rewritten as the take goes on so a take lost mid-way keeps its end.
    @ObservationIgnored var recoveryNote: (note: TakeRecoveryNote, file: URL)?
    /// What the video's parts before the take being recorded already last: its length goal counts them (`videoSeconds`).
    @ObservationIgnored var videoSecondsBefore: TimeInterval = 0
    /// The video's parts as the camera shows them, the part being recorded, and Done's review opening the editor (`+Continuation`).
    var partsInCamera: PartsInCamera?
    var recordingPart: PartsInCamera.PartNumber?
    var reviewOpensEditor = false
    /// Words heard still count though the text stands still: the last line was reached, or Stop was tapped, while the take is recorded.
    @ObservationIgnored var hearsLastWords = false
    @ObservationIgnored var countedWords: CountedWords?
    private var hasStartedSession = false
    /// The camera and mic the creator was already told are missing, so the notice shows once.
    private var noticedLens: CameraLens?
    private var noticedMicrophone: MicrophoneChoice?
    /// The unavailable language the creator was already told about, so the toast shows once.
    var noticedSpeechUnavailable: SpeechUnavailableReason?
    /// Seconds on the same clock as the microphone's buffers (`AudioLevelSample.time`).
    let clock: () -> TimeInterval

    /// Script text and language a recognition was started for.
    struct SpeechSession: Equatable {
        let text: String
        let language: SpeechLanguageRequest
    }

    /// The level meter redraws at most this often; buffers arrive every 20–100 ms.
    static let levelInterval: TimeInterval = 0.05

    init(
        launch: PrompterLaunch,
        library: ScriptLibraryService,
        takes: TakeLibraryService,
        preferences: PreferencesService,
        profile: CreatorProfileService,
        rules: PlatformRulesService,
        camera: CameraControlling,
        audio: AudioLevelMetering,
        microphones: MicrophoneListing,
        speech: SpeechTranscribing,
        languages: LanguageService,
        remote: RemoteControlService,
        watch: WatchLinkService? = nil,
        toast: ToastService,
        microphone: MicrophoneAccess = MicrophoneAccess(),
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        speechRestartDelay: Duration = .seconds(1),
        speechRetryInterval: Duration = .seconds(5),
        countdownTick: Duration = .seconds(1),
        recordingGrace: @escaping @MainActor () -> @MainActor () -> Void = { ApplicationGrace.begin(named: "Cue take") },
        freeSpace: @escaping () -> Int64? = { StorageSpace.available() }
    ) {
        self.freeSpace = freeSpace
        self.speechRestartDelay = speechRestartDelay
        self.speechRetryInterval = speechRetryInterval
        self.countdownTick = countdownTick
        self.recordingGrace = recordingGrace
        scriptID = launch.scriptID
        launchPlatform = launch.platform
        mode = launch.mode
        session = SessionSetupService(preferences: preferences)
        self.library = library
        self.takes = takes
        self.profile = profile
        self.rules = rules
        self.camera = camera
        self.audio = audio
        self.microphones = microphones
        self.speech = speech
        self.languages = languages
        self.remote = remote
        self.watch = watch
        self.toast = toast
        self.microphone = microphone
        self.clock = clock
        reviewingTake = takes.take(id: launch.reviewTakeID)
        openedOnReview = launch.reviewTakeID != nil
        isPractice = launch.isPractice
        editedTakeID = launch.editedTakeID
        textWasMoved = launch.startsAtTheTop
        (startedVideo, askedPart) = (launch.video ?? olderVideoUnderReview, launch.part)
        matchEditedTake()
    }

    // MARK: - Reading

    var script: Script? { library.script(id: scriptID) }

    var hasScript: Bool { script != nil }

    @ObservationIgnored var paragraphCache: (text: String, paragraphs: [String])?

    /// Which way the script reads: its language's direction, whatever the interface's is. The
    /// text view asks every frame, so the answer is kept until the script changes.
    var readsRightToLeft: Bool {
        guard let script else { return false }
        let key = DirectionKey(language: script.language, text: script.text)
        if let cached = directionCache, cached.key == key { return cached.rightToLeft }
        let rightToLeft = ScriptDirection.isRightToLeft(language: script.language, text: script.text)
        directionCache = (key, rightToLeft)
        return rightToLeft
    }

    private struct DirectionKey: Equatable {
        let language: CueLanguage?
        let text: String
    }

    @ObservationIgnored private var directionCache: (key: DirectionKey, rightToLeft: Bool)?

    /// The network this recording is made for: the one chosen on the recorder's chip, else the one it was opened for (a Retake), else
    /// the script's, else (freestyle) the creator's default. Only this session's: the script keeps its own network, and each take is
    /// filed with this one.
    var platform: Platform {
        chosenPlatform ?? launchPlatform ?? script?.platform ?? profile.profile.defaultPlatform
    }

    /// The network's rules (frame, length goals, safe zone). Nil freestyle: no length to reach without a script.
    var preset: PlatformPreset? {
        guard hasScript, !recordsForEdit else { return nil }
        return rules.preset(for: platform, monetizationGoals: profile.profile.monetizationGoals)
    }

    /// What Cue recommends for the recording's network. Freestyle only once the creator chose a network on the chip: opening a
    /// freestyle recording never asks.
    var recommendation: SetupRecommendation? {
        guard hasScript || chosenPlatform != nil else { return nil }
        return SetupRecommendation(platform: platform, preset: rules.preset(for: platform, monetizationGoals: profile.profile.monetizationGoals))
    }

    // MARK: - Lifecycle

    func appear() async {
        hasLeft = false
        startSessionOnce()
        attachDevices()
        refreshFreeSpace()
        guard reviewingTake == nil else { return }
        preparePractice()
        prepareScrollMode()
        await enter(mode)
    }

    func disappear() async {
        hasLeft = true
        letGoOfText()
        rememberPrompterSettings()
        countdownTask?.cancel()
        countdown = nil
        autoStopTask?.cancel()
        practiceTask?.cancel()
        // Before recognition stops, which is who knows the last word read.
        if isRecording { noteTakeEnd() }
        stopVoiceMonitoring()
        pause()
        if isRecording { await stopRecording(openReview: false) }
        remote.detach()
        watch?.detach()
        camera.onRecordingEnded = nil
        await camera.stop()
    }

    /// Reads the free space again (opening the recorder, after each take): the storage line follows it.
    func refreshFreeSpace() {
        freeBytes = freeSpace()
    }

    /// What the creator set in the prompter (Aa, the box, the line, the size, the speed…) is what the next session opens with, as a change
    /// in Settings would be: kept when a sheet closes and when the prompter does. The practice keeps nothing.
    func rememberPrompterSettings() {
        guard !isPractice else { return }
        session.rememberReadingLayout(includingScrollMode: !sessionChoseScrollMode)
    }

    func switchMode(to newMode: PrompterMode) async {
        guard newMode != mode, !isRecording, countdown == nil else { return }
        pause()
        keepPlace(of: mode)
        mode = newMode
        putBackPlace(of: newMode)
        await enter(newMode)
    }

    private func enter(_ mode: PrompterMode) async {
        // Recognition gets ready while the camera starts: neither needs the other.
        startSpeechIfNeeded()
        switch mode {
        case .selfie:
            audio.stopMetering()
            await camera.start(with: session.camera)
            // ✕ while the camera was starting: `disappear` already stopped everything, and nothing starts again behind it.
            guard !hasLeft else { return }
            noticeCaptureFallbacks()
            cameraStarted()
        case .studio:
            // Studio is only the prompter (v30): to rehearse, to set where the text sits for the eyes and how fast it goes, or to
            // read from while another camera films. No camera, no recording, no camera permission; Voice Following listens
            // through the microphone meter.
            audio.stopMetering()
            await camera.stop()
        }
        updateVoiceMonitoring()
    }

    /// Once per session: offer the script's platform recommendation without changing the
    /// creator's saved reading preferences or explicit session adjustments.
    private func startSessionOnce() {
        guard !hasStartedSession else { return }
        hasStartedSession = true
        if reviewingTake == nil, !textWasMoved { putTextWhereTheTakesStopped() }
        offerRecommendation()
    }

    /// The network chip at the end of the bar, with a script or without: it opens "Create for".
    func platformChipTapped() {
        sheet = .destination
    }

    func setScrollMode(_ mode: ScrollMode) {
        bar.touch()
        sessionChoseScrollMode = false
        guard session.prompter.scrollMode != mode else { return }
        session.prompter.scrollMode = mode
    }

    // MARK: - Scrolling

    func updateLayout(contentHeight: Double) {
        guard contentHeight != engine.contentHeight || lineHeight != engine.lineHeight else { return }
        engine.updateLayout(
            contentHeight: contentHeight,
            lineHeight: lineHeight,
            wordCount: ReadTime.wordCount(in: script?.text ?? "")
        )
        reanchorToReadingWord()
    }

    /// Where paragraph `index` sits in the text (top..<bottom), for Voice follow.
    func updateParagraphFrame(_ frame: Range<Double>, at index: Int) {
        // The same measure again changes nothing: the text is put back only when its layout really moved.
        guard index >= 0, paragraphFrames.count <= index || paragraphFrames[index] != frame else { return }
        if paragraphFrames.count <= index {
            paragraphFrames += Array(repeating: frame, count: index + 1 - paragraphFrames.count)
        }
        paragraphFrames[index] = frame
        reanchorToReadingWord()
    }

    func togglePlay() {
        bar.touch()
        guard hasScript else { return }
        if countdown != nil {
            cancelCountdown()
        } else if isPlaying {
            pause()
        } else if let seconds = studioCountdown {
            startCountdown(from: seconds) { [weak self] in self?.play() }
        } else {
            play()
        }
    }

    /// Studio, starting from the top, with a countdown set in Settings: a few seconds to get in front of the other camera.
    private var studioCountdown: Int? {
        guard mode == .studio, !isPractice, engine.progress < 0.01 else { return nil }
        let seconds = session.camera.countdown.rawValue
        return seconds > 0 ? seconds : nil
    }

    func play() {
        guard hasScript, !hasLeft else { return }
        letGoOfText()
        noteRehearsalStart()
        // Read to its end, it starts over; not when Cue put it on its last line to go on from there.
        if engine.isAtEnd, placedText == nil {
            letTextMove()
            engine.rewind()
            resumeSpeech(at: 0)
        }
        // Nothing predicted carries over a pause, and the text waits for the voice again: the first word recognized (or, without
        // recognition, the voice really starting) moves it, and nothing heard before this moment counts.
        speechLead.reset(to: speechTracker.position)
        heardFirstWord = false
        speechOnset.reset()
        if followsSpeech { speech.discardHeard() }
        hearsLastWords = false
        isPlaying = true
        if driver == nil {
            driver = DisplayLinkDriver { [weak self] seconds in self?.advance(by: seconds) }
        }
        driver?.start()
        publishRemoteStatus()
    }

    var drivesText: Bool { driver?.isRunning == true } // The display link runs: only while the text plays.

    func pause() {
        isPlaying = false
        driver?.stop()
        publishRemoteStatus()
    }

    /// The text back at its first word, and the voice listening from there.
    func rewindText() {
        letTextMove(.back)
        isRetake = false
        engine.rewind()
        resumeSpeech(at: 0)
    }

    /// The text at `word`, until it moves; nil: the top, as a script opens.
    func putText(at word: Int?, of words: ScriptWords?) {
        layoutAnchor = word.flatMap { word in words.map { LayoutAnchor(words: $0, word: word) } }
        if layoutAnchor == nil { engine.rewind() }
        resumeSpeech(at: word ?? 0)
        reanchorToReadingWord()
    }

    func jump(lines: Int) {
        letTextMove(lines < 0 ? .back : .forward)
        engine.jump(lines: lines)
        syncSpeechPosition()
    }

    /// One frame of scrolling.
    func advance(by seconds: Double) {
        guard isPlaying else { return }
        let reachedEnd: Bool
        let settings = session.prompter
        let start = engine.offset
        switch settings.scrollMode {
        case .voice where followsSpeech:
            let now = clock()
            showVoice(voiceGate.isSpeaking(at: now), heardAt: now)
            speechLead.advance(to: now, quiet: heardFirstWord ? voiceGate.quietTime(at: now) : nil)
            // Until a word is recognized the text stays exactly where it is.
            guard heardFirstWord else { return }
            guard !isHeldInPlace, !fingerOnText, let target = speechTarget else { return }
            let glideTime = voiceGlide.time(forDistance: target - start, lineHeight: lineHeight)
            reachedEnd = engine.glide(toward: target, by: seconds, glideTime: glideTime)
            if engine.offset > start { voiceMetrics.moved(at: now) }
        case .voice:
            let now = clock()
            showVoice(voiceGate.isSpeaking(at: now), heardAt: now)
            guard isVoiceActive, speechOnset.hasStarted, !isHeldInPlace, !fingerOnText else { return }
            reachedEnd = engine.advance(by: seconds, speed: settings.speed)
            voiceMetrics.moved(at: now)
        case .steady:
            guard !isHeldInPlace, !waitsForTheBeat else { return }
            reachedEnd = engine.advance(by: seconds, speed: settings.speed)
        }
        if engine.offset != start { letTextMove() }
        if reachedEnd {
            pause()
            hearsLastWords = isRecording
            scriptDidEnd()
        }
    }

    /// The speed slider and the remote's − and +: on a 5-word step, within 0.2× to 2× (`PrompterSettings.speedRange`). For this session;
    /// the default speed is in Creator Setup.
    func setSpeed(_ value: Double) {
        bar.touch()
        let speed = PrompterSettings.clampedSpeed(value)
        guard speed != session.prompter.speed else { return }
        session.prompter.speed = speed
        publishRemoteStatus()
    }

    // MARK: - Recording

    /// The big red button: starts the countdown, cancels it, or stops the take (warning first when
    /// stopping short of the monetization minimum).
    func recordButtonTapped() async {
        if countdown != nil {
            cancelCountdown()
            return
        }
        // A take starting, or one being filed: a second tap (or the watch, the remote at the same moment) changes nothing.
        if isStartingTake || isSavingTake { return }
        if isRecording {
            // A part stopped inside the script is never asked to be the video's length: only a take that read to the end is.
            if !showsStopWarning, hasScript, !TakeContinuation.isEnabled || takeReadsToTheEnd,
               MonetizationCheck.secondsMissing(elapsed: videoSeconds, preset: preset) != nil {
                showsStopWarning = true
                return
            }
            await stopRecording()
            return
        }
        endRehearsal()
        guard cameraCanRecord else { return }
        let seconds = session.camera.countdown.rawValue
        if seconds > 0 {
            startCountdown(from: seconds) { [weak self] in
                Haptics.record()
                await self?.beginRecording()
            }
        } else {
            await beginRecording()
        }
    }

    func keepRecording() {
        showsStopWarning = false
    }

    func stopAnyway() async {
        await stopRecording()
    }

    private func startCountdown(from seconds: Int, then action: @escaping @MainActor () async -> Void) {
        pause()
        sheet = nil
        countdown = seconds
        let tick = countdownTick
        countdownTask = Task { [weak self] in
            for remaining in stride(from: seconds, to: 0, by: -1) {
                // Cancelled before its first turn (✕ or leaving Cue right after the tap), it must not put the number back.
                guard !Task.isCancelled else { return }
                self?.countdown = remaining
                self?.publishRemoteStatus()
                // VoiceOver hears each number (the overlay that shows it isn't where its focus is); the last ends before recording starts.
                AccessibilityNotification.Announcement(remaining.formatted(.number.locale(.interface))).post()
                try? await Task.sleep(for: tick)
                if Task.isCancelled { return }
            }
            self?.countdown = nil
            await action()
        }
    }

    /// The creator stopped the countdown (its ✕, the record button, the watch): the numbers go, and VoiceOver hears it, with no toast over the
    /// camera (the number leaving already says it).
    func cancelCountdown() {
        let wasCounting = countdown != nil
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
        publishRemoteStatus()
        if wasCounting { AccessibilityNotification.Announcement(String(localized: "Countdown cancelled")).post() }
    }

    /// The camera runs and nothing has it for a while (a call, Split View): else the creator is told and nothing starts. Asked at the tap
    /// and again when a countdown ends, since a call can take the camera in between.
    private var cameraCanRecord: Bool {
        guard camera.status == .running, camera.interruption == nil else {
            toast.show(camera.interruption?.title ?? String(localized: "The camera isn't ready"), kind: .problem)
            watchOutcome = .failedStart
            // The remote too: at a countdown's end it last heard the countdown.
            publishRemoteStatus()
            return false
        }
        return true
    }

    /// The camera stopped for a while (a call, another app, Split View): a countdown stops, so a take never starts in its middle. A take
    /// already recording is ended and filed by the camera itself (`onRecordingEnded`).
    func cameraInterruptionChanged() {
        if camera.interruption != nil { cancelCountdown() }
    }

    /// Cue left the screen (Home, a call, Siri, Control Center): a countdown stops, so a take never starts unseen. Back on screen, Voice
    /// Following listens again at once if the system took the microphone meanwhile.
    func sceneChanged(isActive: Bool) {
        guard isActive else {
            cancelCountdown()
            refreshRecoveryNote()
            return
        }
        resumeSpeechIfStopped()
    }

    private func beginRecording() async {
        // A take's review over the camera (opened during the countdown) records nothing behind it.
        guard !isStartingTake, !isRecording, reviewingTake == nil, cameraCanRecord else { return }
        letGoOfText()
        isStartingTake = true
        defer { isStartingTake = false }
        // A sheet left open (a take from the Remote or the watch, with no countdown to close it) would change the take while it records.
        sheet = nil
        // Recording without answering the recommendation keeps the Creator Setup, which is what the
        // screen showed.
        session.settleUndecided()
        // The phone does not buzz while the take records: it could be heard in its audio (`AudioRoute.allowHapticsDuringRecording`).
        AudioRoute.allowHapticsDuringRecording(false)
        do {
            // Written before a frame is: a take Cue loses mid-way (closed, out of memory) comes back under this script and network, in
            // this frame and quality (what the camera in use records of it) and with this background.
            let file = try await camera.startRecording()
            noteTakeStart()
            if let file {
                writeRecoveryNote(for: file)
            }
        } catch {
            AudioRoute.allowHapticsDuringRecording(true)
            toast.show(error.localizedDescription, kind: .problem)
            watchOutcome = .failedStart
            publishRemoteStatus()
            return
        }
        recordingStartedAt = .now
        watchOutcome = nil
        keepPlaceWhileTheBoxNarrows()
        isRecording = true
        updateVoiceMonitoring()
        endRecordingGrace = recordingGrace()
        // The creator left while the camera was still starting the take, after `disappear` found nothing to stop: it is
        // filed like a take left mid-way.
        if hasLeft {
            await stopRecording(openReview: false)
            return
        }
        recordingSeconds = 0
        showsStopWarning = false
        bar.collapse()
        noticeCaptureFallbacks()
        if hasScript && session.camera.scrollsWithRecording {
            play()
        } else {
            publishRemoteStatus()
        }
        recordingClock?.cancel()
        recordingClock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.recordingSeconds += 1
            }
        }
    }

    /// Stops the take, files it in the library and opens its review.
    func stopRecording(openReview: Bool = true) async {
        // Stopping already (a second Stop, the script's end at the same moment): one clip, filed once.
        guard isRecording, !isSavingTake else { return }
        letGoOfText()
        recordingClock?.cancel()
        autoStopTask?.cancel()
        showsStopWarning = false
        isSavingTake = true
        // The last words said before Stop are still on their way from the recognizer while the camera closes the file.
        hearsLastWords = hearsLastWords || isPlaying
        pause()
        let clip = await camera.stopRecording()
        // The take ended on its own while it was stopping, and `recordingEndedByItself` filed it: the same clip again would
        // be a second take of one recording (or, its file moved already, a "couldn't be saved" for a take that was).
        guard isRecording else { return }
        AudioRoute.allowHapticsDuringRecording(true)
        isRecording = false
        updateVoiceMonitoring()
        bar.collapse()
        file(clip, openReview: openReview, message: nil)
    }

    /// The take ended on its own: the storage filled up or a call took the camera. What the system could finish is filed as a take,
    /// and a toast says why it stopped (04 · F3).
    func recordingEndedByItself(_ clip: RecordedClip?, reason: RecordingEndReason) {
        guard isRecording else { return }
        letGoOfText()
        recordingClock?.cancel()
        autoStopTask?.cancel()
        showsStopWarning = false
        pause()
        AudioRoute.allowHapticsDuringRecording(true)
        isRecording = false
        updateVoiceMonitoring()
        bar.collapse()
        file(clip, openReview: true, message: reason.toast)
    }

    /// The recorded clip becomes a take; `message` (why it stopped) replaces nothing when the take can't be saved.
    private func file(_ clip: RecordedClip?, openReview: Bool, message: String?) {
        // Leaving noted it already, while recognition was still there to ask (`disappear`).
        if !hasLeft { noteTakeEnd() }
        // Filed or not, the take no longer needs time in the background; the watch hears how it ended.
        defer {
            endRecordingGrace?()
            endRecordingGrace = nil
            isSavingTake = false
            takeReading = nil
            takePart = nil
            videoSecondsBefore = 0
            hearsLastWords = false
            recordingStartedAt = nil
            refreshFreeSpace()
            publishRemoteStatus()
        }
        guard let clip else {
            toast.show(String(localized: "The take couldn't be saved"), kind: .problem)
            watchOutcome = .failedSave
            return
        }
        do {
            let take = try takes.addTake(
                fileAt: clip.url, duration: clip.duration, script: script, camera: session.camera, background: camera.background,
                delivered: (clip.resolution, clip.frameRate), platform: platform, reading: takeReading, part: takePart
            )
            // Said against the format asked for, before a part's camera takes the video's (`matchTheFirstPart`).
            if let message {
                toast.show(message, kind: .problem)
            } else {
                tellIfFormatDiffers(take)
            }
            // A part stopped inside the script keeps the camera, with where the next one starts (`stopsAsAPart`).
            if openReview, let onClipForEdit { onClipForEdit(take) } else if openReview, stopsAsAPart { putTextWhereTheTakesStopped() } else if openReview {
                reviewStartsWithPick = shouldPickBest(after: take)
                reviewingTake = take
            }
            watchOutcome = .saved(take: take.number, seconds: clip.duration)
        } catch {
            // The iPhone full: the library put the recording back where the camera left it, and it comes back at a launch with room
            // (`TakeRecovery`): the creator is told it isn't lost.
            let message = EditorErrorMessage.isOutOfSpace(error)
                ? String(localized: "Storage full · The take comes back when there’s room") : String(localized: "The take couldn't be saved")
            toast.show(message, kind: .problem)
            watchOutcome = .failedSave
        }
    }

    /// "Stop when script ends": a short beat after the last line, then stop; a video still short of its length goal asks first, as Stop does.
    private func scriptDidEnd() {
        if isPractice { practiceTextEnded() }
        guard isRecording, session.camera.stopsWhenScriptEnds else { return }
        if hasScript, MonetizationCheck.secondsMissing(elapsed: videoSeconds, preset: preset) != nil {
            showsStopWarning = true
            return
        }
        autoStopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard let self, !Task.isCancelled, self.isRecording else { return }
            await self.stopRecording()
        }
    }

    // MARK: - Review

    /// From a take's review to the camera, with the text where `placing` puts it (`PrompterViewModel+Continuation`).
    func leaveReview(placing: () -> Void) async {
        reviewingTake = nil
        openedOnReview = false
        mode = .selfie
        placing()
        // A session opened on a take's review never settled how the text scrolls (`appear`): with the microphone refused, Steady.
        prepareScrollMode()
        await enter(.selfie)
    }

    // MARK: - Script

    /// Adds a script to a freestyle session. The camera keeps its current frame; the setup of the recording's network (the one chosen on
    /// the chip, else the script's) is offered.
    func attach(_ script: Script) {
        scriptID = script.id
        engine = PrompterScrollEngine()
        paragraphFrames = []
        readingPlaces = [:]
        putTextWhereTheTakesStopped()
        sheet = nil
        offerRecommendation()
        updateVoiceMonitoring()
        toast.show(String(localized: "Script added"))
    }

    // MARK: - Camera controls

    func cameraSettingsChanged() async {
        // Behind a review the camera may be another recorder's (the timeline's "+" › Camera); Retake sets this one's again.
        guard !isRecording, reviewingTake == nil else { return }
        await camera.apply(session.camera)
        noticeCaptureFallbacks()
    }

    /// When the camera or microphone asked for isn't on this device right now, the take records with another one instead of failing, and a
    /// toast says so, once for each ("AirPods Pro unavailable · Using iPhone Microphone instead"). Cue doesn't touch Bluetooth itself.
    /// With Automatic, the headset it leaves out (`noticeAutomaticMicrophone`).
    private func noticeCaptureFallbacks() {
        let requested = session.camera
        if let active = camera.activeLens, active != requested.lens, noticedLens != requested.lens {
            noticedLens = requested.lens
            toast.show(String(localized: "No \(requested.lens.label) · Using \(active.label)"), kind: .problem)
            return
        }
        let microphone = MicrophoneChoice(id: requested.microphoneID, name: requested.microphoneName)
        guard microphone != .automatic else { return noticeAutomaticMicrophone() }
        guard microphone != noticedMicrophone else { return }
        microphones.refreshInputs()
        guard let notice = MicrophoneFallback.notice(for: microphone, available: microphones.inputs, inUse: microphones.inputInUse) else { return }
        noticedMicrophone = microphone
        toast.show(notice, kind: .problem)
    }
}
