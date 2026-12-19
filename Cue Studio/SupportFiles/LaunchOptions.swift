//
//  LaunchOptions.swift
//  Cue Studio
//

import Foundation

/// Storage the app starts with. Release builds always use the real stores; Debug builds accept
/// launch arguments so UI tests start from a known state:
/// - `-uiTestInMemory`: in-memory scripts, takes and export count, and a throwaway UserDefaults
///   suite.
/// - `-uiTestKeepsDefaults`: with `-uiTestInMemory`, the throwaway suite keeps what the previous launch left in it (a choice made
///   in Settings, read again after a relaunch); without it every launch starts it empty.
/// - `-uiTestSeedSamples`: with the above, starts with the sample scripts and takes.
/// - `-uiTestAIDraft`: with `-uiTestInMemory`, the library also has a long script as Ultra AI writes one (`SampleAIDraft`: 800 words in
///   Portuguese, language on Auto-detect, fact check waiting), first in the list.
/// - `-uiTestTypingProbe`: the script page's words say in their accessibility label how fluid typing in them was (`ScriptTypingProbe`).
/// - `-uiTestAutoType`: a second after the script's words take the keyboard, a sentence is typed into them at a person's pace
///   (`ScriptTypingRobot`), for the probe.
/// - `-uiTestPro`: starts on Cue Pro (read by `StoreManager`); `-uiTestProEnds <days>` with it: Pro won't renew and ends in that many days.
/// - `-uiTestStubAI` / `-uiTestNoAI`: instant, predictable AI, or none at all.
/// - `-uiTestUltra`: AI Scripts Ultra with a stub instead of Gemini (`StubUltraClient`); `-uiTestUltraReviewFails` makes its polish fail,
///   `-uiTestUltraSlow` holds each call for two seconds, `-uiTestUltraPaced` paces each call as Gemini's usually go (a think, then the words
///   in steps: about 24 s in all, the scene round the star filmed), `-uiTestUltraPacedLong` with a polish of 26 s (its comet),
///   `-uiTestUltraLong` polishes a script past a network's top whose own fit fails (the length bar's fit), `-uiTestUltraAllowed` starts with Google
///   processing already allowed,
///   `-uiTestUltraServer <port>` sends its calls to a server the test runs on this Mac instead of the stub (`CueServerUltraClient`, never Cue's),
///   `-uiTestUltraScriptsLeft <0...3>` with that many free scripts left (3 without it), `-uiTestUltraInvite` with the AI used once before (the
///   invitation to try Ultra AI is due).
/// - `-uiTestPCCGeneration`: real AI with PCC preferred, only in memory. `-uiTestInformativeDuration` removes the platform length target for A/B UI tests.
/// - `-uiTestLongTake <seconds>`: "3 morning habits" Take 3 becomes a full-size take that long, with captions (device export
///   measurements); `-uiTestContinuedTasks` turns iOS's continued tasks on for exports in UI tests.
/// - `-uiTestTranslationDownloads`: captions are translated as on an iPhone without Apple Intelligence, which downloads each language the
///   first time (`AppleTranslationRoute`; an iPhone only, the Simulator has no Apple translation).
/// - `-uiTestSlowExport`: the review's exports take a few seconds, so its progress can be seen; `-uiTestStoppedExport`: Take 3's
///   export stopped with Cue the last time, and its review says so.
/// - `-uiTestDemoEdit`: "3 morning habits" Take 3 opens in the editor as the v10 design's demo
///   (`SampleEdit.demo`: two clips, captions, texts, music with a beat, a B-roll window and a voice-over, their files made by
///   `SampleEditMedia`); with `-uiTestDemoTranscript` its words were heard too, for Edit by text. `-uiTestDemoSplit` opens it with
///   a split screen instead of the window (`SampleEdit.demoSplit`). `-uiTestHandStyled`: the demo's title has a color set by
///   hand and its first caption line is emphasized, so a kit or a template has hand-made changes to keep (`ManualChangesOptions`).
/// - `-uiTestImportedFont <Name>`: an imported family called `Name` (five letters, Anton renamed; `DebugFontSeed`), for My fonts.
/// - `-uiTestSeedLibrary`: the media library starts with a logo and a photo (`DebugLibrarySeed`); the library, brand kits and
///   imported fonts live in a folder of the test's own, kept between launches with `-uiTestAssetRoot <name>`.
/// - `-uiTestRealTake <file name or path>`: "3 morning habits" Take 3 plays a copy of one of the creator's own recordings (in
///   Takes, or a path on the Mac for the Simulator; with its motion analysis), in memory: the take itself is never changed
///   (UI tests of Blur area on a real face).
/// - `-uiTestRealParts <take> "<file>@<words>|<words>@<seconds>;…"`: a video in parts made of copies of the creator's own recordings,
///   each read from some words of `take`'s script to others, in memory (`RealPartsSeed`): the recording the creator would have made, stood in for.
/// - `-uiTestRealTakeUnscripted`: with `-uiTestRealTake`, that copy plays as a take with no script linked (captions guess the
///   language spoken, as for a video recorded without one).
/// - `-uiTestSampleVideo`: with the sample takes, writes small real videos behind the "3 morning
///   habits" takes, so Quick edit can play, scrub and trim them (with `-uiTestVoyage`, behind the freestyle take too).
/// - `-uiTestDemoCamera`: the recorder's camera records with no hardware (a small real video per take), for the Simulator.
/// - `-uiTestDemoVoice`: with it, the stand-in camera's microphone hears someone speaking after two quiet seconds.
/// - `-uiTestPartsVideo [draft|missing]`: with the sample takes, "3 morning habits" as two parts never put together (`SamplePartsVideo`;
///   `missing`: with its middle part not recorded).
/// - `-uiTestTakesLibrary`: a busy Takes in place of the sample takes: every section of To finish full, and finished videos gone out each way
///   (`SampleTakesLibrary`).
/// - `-uiTestPrompterLook <smallest|largest|firstUse>`: the prompter's text at its sliders' ends or the first-use look (`PrompterLookSeed`);
///   `-uiTestPrompterProbe`: an invisible probe in the prompter tells UI tests where the text is and how often its layout reported (`PrompterProbe`).
/// - `-uiTestNoTakeContinuation`: every take starts at its script's top, as before `TakeContinuation` (also without `-uiTestInMemory`).
/// - `-uiTestPlainJoins`: every cut exports as in 1.0.2, without the cut slid in a pause, morph cuts or the room's sound (`BetterJoins`).
/// - `-uiTestLayoutProbe`: the prompter's text says where it is measured and which word is on the guide (`prompter.layoutProbe`).
/// - `-uiTestCameraScene <RRGGBB>`: a scene of that colour where the camera's picture goes, to measure what is drawn over it (`CameraBackdrop`).
/// - `-uiTestAppsInstalled`: with the above, the platforms' apps count as installed and take the video (`DemoVideoSharing`:
///   the send-off after "Share to").
/// - `-testInstagramShare`: on a device, try the real Instagram hand-off while other destinations keep the share sheet.
/// - `-testTikTokShare`: on a device, try TikTok's sandbox Share Kit; only the already validated Reels route stays active.
/// - `-uiTestSky <off|serene|adrift|interstellar>`: with the above, the sky starts like that (off otherwise: an endless animation
///   keeps UI tests from finding the app idle).
/// - `-uiTestRemoteConnects`: with the above, a remote "connects" right after pairing starts (UI
///   tests have no second device). Without it the remote link stays offline.
/// - `-uiTestDictation <speech|denied|unavailable|silence|interrupted>`: dictation without a microphone or a
///   model (the simulator has neither): it hears `-uiTestDictationText <words>` a word at a time
///   (`speech`), or is refused the microphone, can't recognize the language, hears nothing, or hears the words and then stops
///   on its own (`interrupted`).
/// - `-uiTestVoiceFollowing <listening|preparing|unavailable>`: the prompter's Voice Following recognition is scripted (the simulator
///   can't recognize speech): it listens and hears nothing, stays getting ready, or can't follow the words here (`ScriptedVoiceFollowing`).
///   It also opens the prompter in Voice Following, the app's default; without it a UI test's prompter opens in Steady, so a test that
///   doesn't look at the voice never waits on a recognizer the simulator doesn't have.
/// - `-uiTestOnboarding`: with the above, the first flight shows (it is off in UI tests otherwise).
/// - `-uiTestPermissions <granted|denied>`: the first flight's permission prompts are answered at once.
/// - `-uiTestVoyage`: the first voyage (the first video guide) is on; without it no UI test sees its card, strip or tips.
/// - `-uiTestVoiceTip`: the My Cue Voice tip needs no second day, script, wait or cap (tests of the tip itself); without it the
///   tip stays away in UI tests (they open the app on one day).
/// - `-uiTestVoiceInvite`: the first idea sent from the AI card with My Cue Voice questions open invites to finish them; without it no UI
///   test sees the invitation.
/// - `-uiTestStarTransition`: the idea's star transition keeps its real timings (3 s at least); UI tests shorten it otherwise.
/// - `-uiTestSlowWriting`: with the stub writer, the script's words arrive on the page slowly enough to look at the page mid-writing.
/// - `-uiTestRealWriting`: the words arrive at the real pace (55 ms a step), and `-uiTestLongScript` makes the stub's script run well past
///   a minute and a half: together, how a long script is written, followed and settled on the page.
/// - `-uiTestFastAnimations`: with the above, no animations (UIKit's sheets and pushes, SwiftUI's transactions), so a UI test
///   never waits for one to end; `CueApp.launch` passes it unless a test asks for real animations.
/// - `-uiTestFreeSpace <MB>`: the iPhone says it has this much room left (the recorder's "About 9 min left in 4K" below 2 GB).
/// - `-uiTestExportsLeft <0...3>`: the free exports that are left (3 without it): 1 is the last one, 0 asks "Your video is ready" on export.
/// - `-uiTestOccasions <region>@<yyyy-mm-dd>`: the ideas' occasions are the ones of that region near that day (`IdeaCalendar`); without it, a UI
///   test has none.
/// - `-uiTestUniverse <sample|newYear|newAccount>`: what "Your universe" holds (the board's APP DATA panel; see `UniverseSeed`).
/// - `-uiTestFakeShareSheet`: a stand-in with Complete and Cancel takes the place of the system share sheet.
/// - `-uiTestFourKTakes`: with the sample takes, every one recorded in 4K (Export options' quality choice is only for 4K recordings).
/// - `-uiTestLowPower`: the editor reads Low Power Mode as on (its notice shows; the Simulator can't turn the mode on).
/// - `-uiTestDifferentiateWithoutColor`: every screen reads Differentiate Without Color as on (`accessibilityDifferentiateWithoutColor`), as
///   if switched on in Settings › Accessibility (`ColorCuesDeviceUITests`). On its own too, without `-uiTestInMemory`.
/// - `-uiTestPreviewFrame <white|black>`: the editor's preview shows a plain white or black frame under what's laid on the video (the
///   Simulator can't play it), to measure the safe zone guide over a light and a dark video (`PreviewStandInFrame`).
/// - `-uiTestDockMotionLog`: the Scripts dock counts its lights (the writer's, the network's, the send arrow's) in `dock.motionLog`.
/// - `-uiTestDockWave`: the Scripts dock's invitations move as on a creator's iPhone: the wave through its first row on each arrival and
///   the field's resting caret blinking (`DockWaveService`). UI tests have neither otherwise, so no test or App Store picture catches them.
/// - `-uiTestShareQueue`: a "Share to universe" queue left for the sample take (the Continue posting card).
/// - `-uiTestSendOffAt <seconds>`: the send-off (8.2) stands still at that second of its timeline.
/// - `-uiTestProAt <seconds>`: the Pro opening stands still at that second of its timeline (to take its pictures).
/// - `-uiTestWelcomeAt <seconds>`: the welcome's opening stands still at that second of its timeline (to take its pictures).
/// - `-uiTestOnboardingStep <welcome|universe|voyage|script|voice|practice>`: with `-uiTestOnboarding`, the first flight opens on that chapter.
/// - `-uiTestTopicBirthAt <seconds>`: on 1.2, three topics are picked and the last one's birth stands still at that second after the pick.
/// - `-uiTestPlatformAt <seconds>`: on 1.3, TikTok is picked and the light of the pick stands still at that second after the pick.
/// - `-uiTestWriterStalls`: with `-uiTestStubAI`, the model never answers (the star transition's slow states; Import my writing still reading).
/// - `-uiTestIdeasSlow`: with `-uiTestStubAI`, the first batch of ideas takes 12 s and the later ones 48 s (Find inspiration waiting for the next ones).
/// - `-uiTestIdeasFail`: with `-uiTestStubAI`, every batch of ideas fails (Find inspiration's "Try again").
/// - `-uiTestAIUnavailable <language|device|off|preparing|cue>`: with `-uiTestStubAI`, Apple Intelligence can't draft, and why: Thai,
///   Hindi, Indonesian and Arabic aren't drafted (`language`), the iPhone can't run it, it is off in iOS, the model is getting ready, or
///   Cue's own On-device AI switch is off (`DraftingAvailability`).
/// - `-uiTestScriptLanguage <locale>`: with `-uiTestInMemory`, Language & Region's Script Language starts on that language (`th-TH`).
/// - `-uiTestChapterAt <seconds>`: the opening of the chapter on screen (1.2 to 1.6) stands still at that second of its timeline.
/// - `-uiTestWelcomeOpening`: the welcome's star opening (1.1) plays in full (about 8 s); UI tests otherwise show its final state.
/// - `-uiTestSceneCapture <on|off>`: the scene starts recorded or mirrored (`on`) or not, and the test runner can start and stop
///   it while the app runs (`SimulatedSceneCapture`): on the free plan the video previews carry Cue's mark (`CaptureWatermark`).
///   Read in `CueStudioApp`.
/// - `-uiTestNotificationAuth <notDetermined|refuses|authorized|denied|provisional>`: with `-uiTestInMemory`, notifications use an in-memory
///   center that answers the permission at once (no system prompt; `notDetermined` by default, which allows when asked).
/// - `-uiTestNotificationTap <script|cleanUp|share|deletedScript|invalid|duplicate|routine|logbook|universe|takeReminder|takeReminderShared|
///   takeReminderGone>`: Cue opens as if launched
///   from that notification (`DebugNotificationTaps`). With `-uiTestNotificationTapUnderStar` the tap comes instead once an idea's star
///   is up and waiting, as when the creator opens a notification during a long script.
/// - `-uiTestNotificationInvite`: Cue's invitation to allow notifications may show (UI tests leave it out otherwise, like the voice tip).
/// - `-uiTestFeatureIntro`: a tool may be introduced after a session at the teleprompter (UI tests leave it out otherwise: it would cover
///   the screen a test goes back to). An introduction a notification asks for (`-uiTestNotificationTap cleanUp`) comes either way.
/// - `-uiTestTopics <list>`: with `-uiTestInMemory`, the creator holds these topics (comma separated: a first-flight topic by its id, `fitness`,
///   or one they typed, `custom:Daily Routine`): Find inspiration's filters with several topics, only typed ones, or none (no argument).
/// - `-uiTestCreatorKind <id>`: with `-uiTestInMemory`, the creator already said what kind of creator they are (`CreatorKind`, e.g. `lawyer`):
///   My Cue Voice's setup and tips start at the question after it.
/// - `-uiTestAppLanguage <lproj>`: with `-uiTestInMemory`, Cue's interface starts in that language
///   (as if picked in Language & Region) without changing the simulator's. The interface language
///   always lives in memory under `-uiTestInMemory`.
struct LaunchOptions {
    var scriptRepository: ScriptRepository = LocalScriptRepository()
    var takeRepository: TakeRepository = LocalTakeRepository()
    var brandRepository: BrandRepository = LocalBrandRepository()
    /// Where the media library, the brand kits and the imported fonts keep their files and lists; nil is Application Support.
    /// UI tests use a folder of their own (`-uiTestAssetRoot <name>` keeps it between launches, to test reopening).
    var assetRoot: URL?
    /// The camera the recorder uses; nil is the real one (`AppServices.camera`).
    var recorderCamera: CameraControlling?
    var draftStore: QuickEditDraftStoring = QuickEditDraftStore()
    var exportCounter: ExportCountStoring = KeychainExportCountStore()
    var exportLedger: ExportLedgerStoring = FileExportLedgerStore()
    /// The invites' install id and rewards (the Keychain; in memory under UI tests).
    var referralStore: ReferralStateStoring = KeychainReferralStateStore()
    /// Cue's server for the invites; nil (no invites offered) where Firebase doesn't run, and under UI tests unless `-uiTestReferral`.
    var makeReferralClient: @MainActor () -> (any ReferralClient)? = { CueServerReferralClient.make() }
    /// Nil is the real sharing (`VideoSharingService`).
    var sharing: VideoSharing?
    /// Debug builds give a new install its free exports back (the Keychain count outlives a reinstall). Not under UI tests:
    /// their throwaway defaults would make every launch look like a new install.
    var resetsExportsOnNewInstall = false
    var defaults: UserDefaults = .standard
    /// UI tests and previews swap in rules read from the bundle only (no cache, no download).
    var platformRules: PlatformRulesService = PlatformRulesService()
    var writer: ScriptWriting = ScriptAIService()
    /// Ultra AI is offered from launch: a Release build with Firebase running (TestFlight and the App Store alike; Cue's server keeps each
    /// creator's credits, DESIGN_PROJECT §57), Debug with Firebase running or the lab set up, or a UI test's stub.
    var ultraAvailable = false
    /// Ultra AI's client, made only when a permitted script is first written (`UltraScriptService`).
    var makeUltraClient: @MainActor () -> (any UltraModelClient)? = { nil }
    /// Where the lab counts its calls: the app's standard defaults, which a UI test's throwaway suite can't reset (only the stub counts there).
    var ultraBudgetDefaults: UserDefaults = .standard
    /// Nil is the model on this iPhone (`AppleWritingStyleReader`).
    var styleReader: (any WritingStyleReading)?
    var remoteTransport: RemoteTransport = NearbyRemoteTransport()
    /// The Apple Watch companion's channel: WatchConnectivity, or nothing in UI tests (`InMemoryWatchTransport`).
    var watchTransport: WatchTransport = WatchConnectivityTransport()
    var languageStore: AppLanguageStoring = SystemAppLanguageStore()
    /// What the device can do in each language; the system's own answers unless a test gives a fixed list.
    var languageCapabilities: LanguageCapabilityChecking = AppleLanguageCapabilityChecker()
    /// Nil is the real microphone and recognizer.
    var dictation: DictationService?
    /// The prompter's Voice Following recognition; nil is the real one (`-uiTestVoiceFollowing`).
    var prompterSpeech: SpeechTranscribing?
    /// How long each few words of a script the AI writes stay on screen before the next arrive.
    var scriptRevealPause: Duration = .milliseconds(55)
    /// The first flight (onboarding) shows on a fresh install. UI tests turn it off unless `-uiTestOnboarding`.
    var showsOnboarding = true
    /// The system's permission prompts; UI tests answer them at once (`-uiTestPermissions granted|denied`).
    var permissions: PermissionRequesting?
    /// UI tests must not bring up the system's "icon changed" alert: the icon choice stays in memory.
    var isInMemory = false
    /// iOS's continued tasks for exports (off in UI tests unless `-uiTestContinuedTasks`).
    var usesContinuedTasks = true
    /// `-uiTestSlowExport`: the review's exports take a few seconds (`SlowVideoExporter`).
    var slowExports = false
    /// UI tests: the platforms' apps count as installed (`-uiTestAppsInstalled`).
    var appsAreInstalled = false
    /// UI tests of the My Cue Voice tip: its gates are open (`-uiTestVoiceTip`).
    var voiceTipSkipsGates = false
    /// The invitation to finish My Cue Voice on the first idea sent; UI tests see it only with `-uiTestVoiceInvite`.
    var invitesVoiceOnSend = true
    /// UI tests of the first voyage: the guide is on (`-uiTestVoyage`); every other UI test runs without it.
    var showsVoyage = false
    /// UI tests of the star transition: it takes its real time (`-uiTestStarTransition`).
    var keepsStarTransitionTimings = false
    /// UI tests: nothing animates (`-uiTestFastAnimations`).
    var animationsOff = false
    /// UI tests of the welcome: the star's opening plays in full (`-uiTestWelcomeOpening`).
    var keepsWelcomeOpening = false
    /// UI tests: a stand-in for the system share sheet (`-uiTestFakeShareSheet`).
    var fakesShareSheet = false
    /// UI tests: the editor reads Low Power Mode as on (`-uiTestLowPower`).
    var forcesLowPowerMode = false
    /// UI tests: every screen reads Differentiate Without Color as on (`-uiTestDifferentiateWithoutColor`).
    var differentiatesWithoutColor = false
    /// UI tests: a white or black frame in place of the editor's video (`-uiTestPreviewFrame`).
    var previewStandInFrame: PreviewStandInFrame?
    /// UI tests: the Scripts dock counts its lights (`-uiTestDockMotionLog`).
    var logsDockMotion = false
    /// The dock's wave plays and its caret blinks; UI tests turn them off unless `-uiTestDockWave`.
    var movesDockInvitations = true
    /// UI tests: the welcome's opening is frozen at this second (`-uiTestWelcomeAt`).
    var welcomeFrozenTime: Double?
    /// UI tests: the Pro opening is frozen at this second (`-uiTestProAt`).
    var proFrozenTime: Double?
    /// UI tests: the first flight opens on this chapter (`-uiTestOnboardingStep`) and its opening stands still at a second (`-uiTestChapterAt`).
    var onboardingStep: OnboardingStep?
    var chapterFrozenTime: Double?
    var topicBirthFrozenAge: Double?
    var platformPickFrozenAge: Double?
    /// UI tests: the send-off stands still at this second (`-uiTestSendOffAt`).
    var sendOffFrozenTime: Double?
    /// UI tests: how many of the free exports are already used (`-uiTestExportsLeft`).
    var exportsUsed = 0
    /// Nil is the system's notification center; UI tests use one in memory that never shows the permission prompt.
    var notificationCenter: NotificationCenterClient?
    /// UI tests: Cue opens as if launched from this notification (`-uiTestNotificationTap`).
    var notificationTap: String?
    /// UI tests: that tap comes once an idea's star waits, not at launch (`-uiTestNotificationTapUnderStar`).
    var notificationTapUnderStar = false
    /// Cue's invitation to allow notifications; UI tests leave it out unless `-uiTestNotificationInvite`.
    var notificationInvites = true
    /// A tool's introduction after a session at the teleprompter; UI tests leave it out unless `-uiTestFeatureIntro`.
    var sessionIntros = true
    /// UI tests: the region and the day the ideas' occasions are worked out for (`-uiTestOccasions BR@2026-05-01`); without it, no occasion.
    var occasionsRegion: String?
    var occasionsToday: Date?

    /// The arguments that stand a screen still at a second of its timeline (to take its pictures), and the milestone to open on.
    private static func readFrozenTimes(_ arguments: [String], into options: inout LaunchOptions) {
        func value(_ name: String) -> String? {
            arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        options.sendOffFrozenTime = value("-uiTestSendOffAt").flatMap(Double.init)
        options.proFrozenTime = value("-uiTestProAt").flatMap(Double.init)
        options.welcomeFrozenTime = value("-uiTestWelcomeAt").flatMap(Double.init)
        options.chapterFrozenTime = value("-uiTestChapterAt").flatMap(Double.init)
        options.topicBirthFrozenAge = value("-uiTestTopicBirthAt").flatMap(Double.init)
        options.platformPickFrozenAge = value("-uiTestPlatformAt").flatMap(Double.init)
        options.onboardingStep = value("-uiTestOnboardingStep").flatMap { name in OnboardingStep.allCases.first { "\($0)" == name } }
        if let occasions = value("-uiTestOccasions")?.split(separator: "@").map(String.init), occasions.count == 2 {
            let parts = occasions[1].split(separator: "-").compactMap { Int($0) }
            options.occasionsRegion = occasions[0]
            options.occasionsToday = parts.count == 3 ? Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) : nil
        }
    }

    #if DEBUG
    /// `-uiTestTopics fitness,custom:Daily Routine`: a profile that holds those topics and nothing else.
    /// `-uiTestScriptLanguage` and `-uiTestAIUnavailable`: the Script Language to start on, and why Apple Intelligence can't draft. Cue's own
    /// switch (`cue`) is a preference that Settings › Privacy & AI data reads from the defaults; the others are the stub writer's.
    /// `-uiTestUltra`: Ultra AI with the stub client, its permission and call count in the test's own defaults.
    private static func readUltra(_ arguments: [String], into options: inout LaunchOptions) {
        guard arguments.contains("-uiTestUltra") else { return }
        let stub = StubUltraClient(
            reviewFails: arguments.contains("-uiTestUltraReviewFails"), delay: arguments.contains("-uiTestUltraSlow") ? .seconds(2) : .zero,
            pace: arguments.contains("-uiTestUltraPacedLong") ? .long : (arguments.contains("-uiTestUltraPaced") ? .usual : nil),
            writesLong: arguments.contains("-uiTestUltraLong")
        )
        options.ultraAvailable = true
        options.makeUltraClient = { stub }
        if let index = arguments.firstIndex(of: "-uiTestUltraServer"), arguments.indices.contains(index + 1), let port = UInt16(arguments[index + 1]) {
            let local = CueServerUltraClient(endpoint: URL(string: "http://127.0.0.1:\(port)"), defaults: options.defaults, appCheckToken: { "test" })
            options.makeUltraClient = { local }
        }
        options.ultraBudgetDefaults = options.defaults
        if arguments.contains("-uiTestUltraAllowed") { options.defaults.set(Date.now, forKey: UltraConsentService.key) }
        if arguments.contains("-uiTestUltraInvite") { options.defaults.set(UltraInviteService.usesBefore, forKey: UltraInviteService.usesKey) }
        if let index = arguments.firstIndex(of: "-uiTestUltraScriptsLeft"), arguments.indices.contains(index + 1), let left = Int(arguments[index + 1]) {
            options.defaults.set(max(0, UsagePolicy.freeUltraScripts - left), forKey: UltraAllowanceService.freeUsedKey)
        }
    }

    /// `-uiTestReferral`: invites with the stub server (code K7M2QX); `-uiTestReferralFriends <n>` friends who already exported their first video,
    /// `-uiTestReferralJoined` this iPhone already typed a friend's code. Without it, a UI test offers no invites.
    private static func readReferral(_ arguments: [String], into options: inout LaunchOptions) {
        var state: ReferralLocalState?
        options.makeReferralClient = { nil }
        if arguments.contains("-uiTestReferral") {
            let friends = arguments.firstIndex(of: "-uiTestReferralFriends").flatMap {
                arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil
            } ?? 0
            let stub = StubReferralClient(friends: friends)
            options.makeReferralClient = { stub }
            if arguments.contains("-uiTestReferralJoined") {
                state = ReferralLocalState(installID: UUID(), joinedCode: StubReferralClient.friendCode)
            }
        }
        options.referralStore = InMemoryReferralStateStore(state: state)
    }

    /// Voice Following is the default, but the simulator can't recognize speech: a UI test's prompter opens Steady unless the test scripts
    /// the recognition (`-uiTestVoiceFollowing`). `-uiTestPrompterLook` starts the text at its sliders' ends or the first-use look
    /// (`PrompterLookSeed`).
    private static func readPrompterMode(_ arguments: [String], into defaults: UserDefaults) {
        // The owner's first look (`PrompterSettings.firstUse`), Steady unless the test scripts the voice; Voice Following alone leaves the defaults.
        let followsVoice = arguments.contains("-uiTestVoiceFollowing")
        var settings = followsVoice ? PrompterSettings() : PrompterSettings.firstUse(regularWidth: PreferencesService.isRegularWidthDevice)
        if !followsVoice { settings.scrollMode = .steady }
        if let index = arguments.firstIndex(of: "-uiTestPrompterLook"), arguments.indices.contains(index + 1),
           let look = PrompterLookSeed(rawValue: arguments[index + 1]) {
            look.apply(to: &settings)
        }
        guard settings != PrompterSettings() else { return }
        defaults.set(try? JSONEncoder().encode(settings), forKey: DefaultsKey.prompterSettings)
    }

    private static func readGenerationExperiment(_ arguments: [String], into options: inout LaunchOptions) {
        guard arguments.contains("-uiTestPCCGeneration") else { return }
        let writer = ScriptAIService(preferredModel: .privateCloud)
        writer.uiTestDurationPolicy = arguments.contains("-uiTestInformativeDuration") ? .informative : .targeted
        options.writer = writer
    }

    private static func readDrafting(_ arguments: [String], into defaults: UserDefaults) -> StubScriptWriter.Unavailable? {
        if let index = arguments.firstIndex(of: "-uiTestScriptLanguage"), arguments.indices.contains(index + 1),
           let language = CueLanguage(rawValue: arguments[index + 1]) {
            defaults.set(language.rawValue, forKey: DefaultsKey.scriptLanguage)
        }
        guard let index = arguments.firstIndex(of: "-uiTestAIUnavailable"), arguments.indices.contains(index + 1),
              let unavailable = StubScriptWriter.Unavailable(rawValue: arguments[index + 1]) else { return nil }
        if unavailable == .cue { defaults.set(false, forKey: DefaultsKey.onDeviceAI) }
        return unavailable
    }

    private static func writeTopics(_ list: String, to defaults: UserDefaults) {
        var profile = CreatorProfile()
        for item in list.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) where !item.isEmpty {
            if item.hasPrefix("custom:") {
                profile.customTopics.append(String(item.dropFirst("custom:".count)))
            } else if let niche = Niche(rawValue: item) {
                profile.niches.append(niche)
            }
        }
        defaults.set(try? JSONEncoder().encode(profile), forKey: DefaultsKey.creatorProfile)
    }

    /// The profile a UI test starts with: `-uiTestTopics`, then `-uiTestCreatorKind`.
    private static func writeProfile(_ arguments: [String], to defaults: UserDefaults) {
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        if let topics = value("-uiTestTopics") { writeTopics(topics, to: defaults) }
        if let kind = value("-uiTestCreatorKind") { writeCreatorKind(kind, to: defaults) }
    }

    /// `-uiTestCreatorKind lawyer`: the profile (the topics' one, if any) holds that kind of creator and its role.
    private static func writeCreatorKind(_ id: String, to defaults: UserDefaults) {
        guard let kind = CreatorKind.find(id) else { return }
        var profile = defaults.data(forKey: DefaultsKey.creatorProfile)
            .flatMap { try? JSONDecoder().decode(CreatorProfile.self, from: $0) } ?? CreatorProfile()
        profile.creatorKind = kind.id
        profile.role = kind.role
        defaults.set(try? JSONEncoder().encode(profile), forKey: DefaultsKey.creatorProfile)
    }
    #endif

    #if DEBUG
    /// The sample takes a UI test starts with (`-uiTestSeedSamples`): all recorded in 4K with `-uiTestFourKTakes`, and "3 morning habits"
    /// Take 3 as the design's edit with `-uiTestDemoEdit`.
    private static func sampleTakes(seeded: Bool, arguments: [String]) -> [Take] {
        var takes = seeded ? SampleTakes.all() : []
        // Every sample take recorded in 4K (Export options' quality choice).
        if arguments.contains("-uiTestFourKTakes") { for index in takes.indices { takes[index].resolution = .uhd4K } }
        // The editor's demo: "3 morning habits" Take 3 becomes the design's 21.6 s edit.
        if arguments.contains("-uiTestDemoEdit"), let index = takes.firstIndex(where: {
            $0.scriptID == SampleScripts.morningHabits.id && $0.number == 3
        }) {
            takes[index].duration = SampleEdit.duration
            takes[index].fileName = "sample-demo-edit.mov"
            let heard = arguments.contains("-uiTestDemoTranscript")
            takes[index].edit = arguments.contains("-uiTestDemoSplit")
                ? SampleEdit.demoSplit(aspect: takes[index].aspect, heard: heard)
                : SampleEdit.demo(aspect: takes[index].aspect, heard: heard)
            if arguments.contains("-uiTestHandStyled"), var edit = takes[index].edit {
                if let title = edit.texts.firstIndex(where: { $0.graphic == nil }) {
                    edit.texts[title].color = .yellow
                    edit.texts[title].customized.insert(.color)
                }
                if !edit.captions.isEmpty { edit.captions[0].lineStyle = CaptionLineStyle(isEmphasized: true, size: .bigger) }
                takes[index].edit = edit
            }
            SampleEditMedia.writeMissing()
        }
        return takes
    }
    #endif

    static func fromProcess() -> LaunchOptions {
        var options = LaunchOptions()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        options.resetsExportsOnNewInstall = !arguments.contains("-uiTestInMemory")
        options.differentiatesWithoutColor = arguments.contains("-uiTestDifferentiateWithoutColor")
        // Cue's server (as on TestFlight), Gemini through the lab's Firebase app or Claude with the lab's key, whichever the lab picked
        // (`UltraLabProvider`).
        options.ultraAvailable = UltraLabClient.isOffered
        options.makeUltraClient = { UltraLabClient() }
        if arguments.contains("-uiTestInMemory") {
            options.isInMemory = true
            options.appsAreInstalled = arguments.contains("-uiTestAppsInstalled")
            let seeded = arguments.contains("-uiTestSeedSamples")
            let aiDraft = arguments.contains("-uiTestAIDraft") ? [SampleAIDraft.script] : []
            options.scriptRepository = InMemoryScriptRepository(scripts: aiDraft + (seeded ? SampleScripts.all : []))
            options.brandRepository = InMemoryBrandRepository()
            let rootName = arguments.firstIndex(of: "-uiTestAssetRoot").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
            options.assetRoot = URL.temporaryDirectory.appending(path: "UITestAssets-\(rootName ?? UUID().uuidString)", directoryHint: .isDirectory)
            if arguments.contains("-uiTestDemoCamera") { options.recorderCamera = DemoCamera() }
            var takes = Self.sampleTakes(seeded: seeded, arguments: arguments)
            let partsVideo = SamplePartsVideo(arguments: arguments)
            partsVideo?.seed(&takes)
            let busyLibrary = SampleTakesLibrary(arguments: arguments)
            takes = busyLibrary?.takes ?? takes
            let repository = InMemoryTakeRepository(takes: takes)
            options.takeRepository = repository
            let drafts = InMemoryQuickEditDraftStore()
            partsVideo?.seed(drafts, with: takes)
            busyLibrary?.seed(drafts)
            options.draftStore = drafts
            if let index = arguments.firstIndex(of: "-uiTestExportsLeft"), arguments.indices.contains(index + 1), let left = Int(arguments[index + 1]) {
                options.exportsUsed = max(0, UsagePolicy.freeExports - left)
            }
            options.exportCounter = InMemoryExportCountStore(count: options.exportsUsed)
            Self.readReferral(arguments, into: &options)
            options.exportLedger = InMemoryExportLedgerStore(operations: busyLibrary?.operations ?? [])
            if options.appsAreInstalled { options.sharing = DemoVideoSharing() }
            // Videos written by an earlier launch stay in the temporary folder: without the flag
            // they go, so every launch starts from the state it asked for.
            options.usesContinuedTasks = arguments.contains("-uiTestContinuedTasks")
            options.slowExports = arguments.contains("-uiTestSlowExport")
            let habits = takes.filter { $0.scriptID == SampleScripts.morningHabits.id }
            let freestyle = takes.filter { $0.scriptID == nil }
            // A long, full-size take with captions for measuring exports on a device (`-uiTestLongTake <seconds>`).
            if let flag = arguments.firstIndex(of: "-uiTestLongTake"), arguments.indices.contains(flag + 1),
               let seconds = Double(arguments[flag + 1]), let index = takes.firstIndex(where: {
                   $0.scriptID == SampleScripts.morningHabits.id && $0.number == 3
               }) {
                takes[index].duration = seconds
                takes[index].fileName = "sample-long-\(Int(seconds)).mov"
                takes[index].edit = SampleEdit.long(seconds: seconds, aspect: takes[index].aspect)
                try? repository.saveTakes(takes)
                SampleVideo.writeLong(to: repository.videoURL(named: takes[index].fileName), seconds: seconds)
            }
            UITestLeftovers.removeOldExports()
            // One of the creator's own recordings opened as "3 morning habits" Take 3, from a copy (a hard link) in the temporary
            // folder, with its motion analysis: the editor works on it in memory and the take itself, its edit and its draft are
            // never touched (`-uiTestRealTake <file name in Takes>`, device UI tests of Blur area on a real face).
            Self.openRealTake(asked: arguments, in: &takes, repository: repository)
            RealPartsSeed.add(asked: arguments, to: &takes, repository: repository)
            Self.filmSamples(asked: arguments, habits: habits, freestyle: freestyle, repository: repository)
            let suite = "studio.cue.uitests"
            if !arguments.contains("-uiTestKeepsDefaults") { UserDefaults().removePersistentDomain(forName: suite) }
            options.defaults = UserDefaults(suiteName: suite) ?? .standard
            // "3 morning habits" Take 3 was exporting when Cue last stopped (its review shows the stopped notice).
            if arguments.contains("-uiTestStoppedExport"), let take = takes.first(where: {
                $0.scriptID == SampleScripts.morningHabits.id && $0.number == 3
            }) {
                options.defaults.set([take.id.uuidString], forKey: DefaultsKey.exportsInFlight)
            }
            Self.readPrompterMode(arguments, into: options.defaults)
            // A sky that never stops drawing keeps a UI test from ever finding the app idle: tests start with it off
            // (`-uiTestSky serene|adrift|interstellar` brings it back for the ones that look at it).
            if let flag = arguments.firstIndex(of: "-uiTestSky"), arguments.indices.contains(flag + 1) {
                options.defaults.set(arguments[flag + 1], forKey: DefaultsKey.skyDensity)
            } else {
                options.defaults.set(SkyDensity.off.rawValue, forKey: DefaultsKey.skyDensity)
            }
            Self.writeProfile(arguments, to: options.defaults)
            if let index = arguments.firstIndex(of: "-uiTestUniverse"), arguments.indices.contains(index + 1),
               let kind = UniverseSeed.Kind(rawValue: arguments[index + 1]) {
                UniverseSeed.apply(kind, to: options.defaults)
            }
            busyLibrary?.seed(options.defaults)
            options.fakesShareSheet = arguments.contains("-uiTestFakeShareSheet")
            options.forcesLowPowerMode = arguments.contains("-uiTestLowPower")
            if let flag = arguments.firstIndex(of: "-uiTestPreviewFrame"), arguments.indices.contains(flag + 1) {
                options.previewStandInFrame = PreviewStandInFrame(rawValue: arguments[flag + 1])
            }
            options.logsDockMotion = arguments.contains("-uiTestDockMotionLog")
            options.movesDockInvitations = arguments.contains("-uiTestDockWave")
            // A "Share to universe" queue the creator left: TikTok then Reels for the sample take (`-uiTestShareQueue`).
            let habits3 = takes.first { $0.scriptID == SampleScripts.morningHabits.id && $0.number == 3 }
            if arguments.contains("-uiTestShareQueue"), let take = habits3 {
                let queue = ShareQueue(takeID: take.id, operationID: UUID(), title: take.scriptTitle, networks: [.tiktok, .reels])
                options.defaults.set(try? JSONEncoder().encode([queue]), forKey: DefaultsKey.shareQueues)
            }
            options.platformRules = PlatformRulesService(cacheURL: nil, remoteURL: nil)
            options.showsOnboarding = arguments.contains("-uiTestOnboarding")
            options.voiceTipSkipsGates = arguments.contains("-uiTestVoiceTip")
            options.invitesVoiceOnSend = arguments.contains("-uiTestVoiceInvite")
            options.showsVoyage = arguments.contains("-uiTestVoyage")
            options.keepsStarTransitionTimings = arguments.contains("-uiTestStarTransition")
            options.animationsOff = arguments.contains("-uiTestFastAnimations")
            options.keepsWelcomeOpening = arguments.contains("-uiTestWelcomeOpening")
            Self.readFrozenTimes(arguments, into: &options)
            if let index = arguments.firstIndex(of: "-uiTestPermissions"), arguments.indices.contains(index + 1) {
                options.permissions = StubPermissions(grants: arguments[index + 1] != "denied")
            }
            options.remoteTransport = DemoRemoteTransport(connects: arguments.contains("-uiTestRemoteConnects"))
            options.watchTransport = InMemoryWatchTransport()
            let notificationStart = arguments.firstIndex(of: "-uiTestNotificationAuth").flatMap { index in
                arguments.indices.contains(index + 1) ? InMemoryNotificationCenter.Start(rawValue: arguments[index + 1]) : nil
            }
            options.notificationCenter = InMemoryNotificationCenter(start: notificationStart ?? .notDetermined)
            options.notificationInvites = arguments.contains("-uiTestNotificationInvite")
            options.sessionIntros = arguments.contains("-uiTestFeatureIntro")
            options.notificationTapUnderStar = arguments.contains("-uiTestNotificationTapUnderStar")
            options.notificationTap = arguments.firstIndex(of: "-uiTestNotificationTap").flatMap { index in
                arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
            }
            let appLanguage = arguments.firstIndex(of: "-uiTestAppLanguage").flatMap { index in
                arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
            }
            options.languageStore = InMemoryAppLanguageStore(chosenLocalization: appLanguage)
            if let index = arguments.firstIndex(of: "-uiTestDictation"), arguments.indices.contains(index + 1),
               let scenario = ScriptedDictation.Scenario(rawValue: arguments[index + 1]) {
                let text = arguments.firstIndex(of: "-uiTestDictationText").flatMap { textIndex in
                    arguments.indices.contains(textIndex + 1) ? arguments[textIndex + 1] : nil
                } ?? "a video about my morning coffee routine"
                let scripted = ScriptedDictation(scenario: scenario, text: text)
                options.dictation = DictationService(audio: scripted, speech: scripted, microphone: scripted.microphone)
            }
            if let index = arguments.firstIndex(of: "-uiTestVoiceFollowing"), arguments.indices.contains(index + 1),
               let scenario = ScriptedVoiceFollowing.Scenario(rawValue: arguments[index + 1]) {
                options.prompterSpeech = ScriptedVoiceFollowing(scenario: scenario)
            }
            let unavailable = Self.readDrafting(arguments, into: options.defaults)
            Self.readGenerationExperiment(arguments, into: &options)
            Self.readUltra(arguments, into: &options)
            if arguments.contains("-uiTestStubAI") || arguments.contains("-uiTestNoAI") {
                options.writer = StubScriptWriter(
                    available: !arguments.contains("-uiTestNoAI"), stalls: arguments.contains("-uiTestWriterStalls"),
                    ideasDelay: arguments.contains("-uiTestIdeasSlow") ? .seconds(12) : nil, ideasFail: arguments.contains("-uiTestIdeasFail"),
                    writesLong: arguments.contains("-uiTestLongScript"), unavailable: unavailable
                )
                options.styleReader = arguments.contains("-uiTestNoAI") ? NoStyleReader() : StubStyleReader(stalls: arguments.contains("-uiTestWriterStalls"))
                // A test never waits for words to arrive one by one, unless it is looking at them arrive (slowly, or at the real pace).
                options.scriptRevealPause = arguments.contains("-uiTestSlowWriting") ? .milliseconds(2_000)
                    : arguments.contains("-uiTestRealWriting") ? .milliseconds(55) : .zero
            }
        }
        #else
        // TestFlight and the App Store: Ultra AI through Cue's server, which keeps each creator's credits and Cue's daily spending cap.
        options.makeUltraClient = { CueServerUltraClient.make() }
        options.ultraAvailable = UltraAppCheck.isReady
        #endif
        return options
    }

    #if DEBUG
    /// `-uiTestSampleVideo`: real videos behind the "3 morning habits" takes. With `-uiTestVoyage` the freestyle take has one too: Share to
    /// universe shows the first voyage's tip only for a take with no network of its own. A launch without them takes the files away (the
    /// folder outlives launches).
    private static func filmSamples(asked arguments: [String], habits: [Take], freestyle: [Take], repository: InMemoryTakeRepository) {
        let films = arguments.contains("-uiTestSampleVideo")
        for (takes, hasVideo) in [(habits, films), (freestyle, films && arguments.contains("-uiTestVoyage"))] {
            if hasVideo {
                SampleVideo.writeMissing(for: takes, in: repository)
            } else {
                SampleVideo.remove(for: takes, in: repository)
            }
        }
    }

    /// With `-uiTestRealTake <file name>`, "3 morning habits" Take 3 made to play a hard link of the creator's recording (in
    /// Takes) and its motion analysis, from the temporary folder.
    private static func openRealTake(asked arguments: [String], in takes: inout [Take], repository: InMemoryTakeRepository) {
        guard let flag = arguments.firstIndex(of: "-uiTestRealTake"), arguments.indices.contains(flag + 1),
              let index = takes.firstIndex(where: { $0.scriptID == SampleScripts.morningHabits.id && $0.number == 3 }) else { return }
        // A file name in Takes on the iPhone; on the Simulator, a path on the Mac.
        let asked = arguments[flag + 1]
        let original = asked.hasPrefix("/")
            ? URL(filePath: asked)
            : URL.applicationSupportDirectory.appending(path: "Takes", directoryHint: .isDirectory).appending(path: asked)
        let name = "real-" + original.lastPathComponent
        let copy = repository.videoURL(named: name)
        for (from, to) in [(original, copy), (MotionAnalysisStore.url(forRecording: original), MotionAnalysisStore.url(forRecording: copy))] {
            try? FileManager.default.removeItem(at: to)
            if (try? FileManager.default.linkItem(at: from, to: to)) == nil { try? FileManager.default.copyItem(at: from, to: to) }
        }
        takes[index].fileName = name
        // Its length and shape from its motion analysis (read at once, as the take's own were when it was saved).
        if let analysis = MotionAnalysisStore.load(forRecording: copy) {
            takes[index].duration = analysis.duration
            takes[index].aspect = analysis.width > analysis.height ? .landscape : .portrait
        }
        takes[index].edit = nil
        // Its own record in the library next to it (read only, never saved back): its length, shape and the script it was
        // recorded with. Without it the take kept the English sample's script, and its captions came out of that script, not
        // of what was said; with no record, it plays as recorded without one.
        let library = original.deletingLastPathComponent().appending(path: "takes.json")
        let record = (try? Data(contentsOf: library))
            .flatMap { try? JSONDecoder.library.decode(LossyList<Take>.self, from: $0) }?
            .elements.first { $0.fileName == original.lastPathComponent }
        if let record {
            takes[index].duration = record.duration
            takes[index].aspect = record.aspect
        }
        takes[index].scriptReference = record?.scriptReference
        if record?.scriptReference == nil || arguments.contains("-uiTestRealTakeUnscripted") {
            // No script of its own and none that matches it: `captionScript` is nil, as for a take recorded without one.
            takes[index].scriptReference = nil
            takes[index].scriptVersion = nil
        }
        try? repository.saveTakes(takes)
    }
    #endif
}
