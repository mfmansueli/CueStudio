//
//  PrompterView.swift
//  Cue Studio
//

import SwiftUI

/// Full-screen prompter session: Selfie or Studio mode, then the review of each take.
struct PrompterView: View {
    @State private var viewModel: PrompterViewModel
    /// Where the safe area ends, from the top of the screen: Display and camera sheets stop between
    /// the Selfie text window and here, so the script stays in sight.
    @State private var safeAreaBottom: CGFloat = 0
    /// The Takes tab's Share or Edit, taken once by the first review that opens.
    @State private var launchActionTaken = false
    /// The review on screen was reached by a swipe from another take.
    @State private var arrivedFromNeighbor = false
    /// The review on screen went on with another take without being opened again (`TakeReviewView.onReplaced`): the take, and the one the review
    /// was opened on.
    @State private var replacedReview: (take: UUID, opened: UUID)?
    /// Raised when a review that went on in place gives way to another: a new one, even on the take it was opened on.
    @State private var reviewRound = 0
    /// Reports a frozen teleprompter, with "Help improve Cue" on (`PrompterHangWatchdog`).
    @State private var hangWatchdog = PrompterHangWatchdog()
    private let services: AppServices
    /// Open over the editor for one more clip (the timeline's "+" › Camera).
    private let forEdit: RecorderForEdit?

    @Environment(PresentationService.self) private var presentation
    @Environment(ScriptLibraryService.self) private var library
    @Environment(CreatorProfileService.self) private var profile
    @Environment(DocumentImportService.self) private var importer
    @Environment(ToastService.self) private var toast
    @Environment(LanguageService.self) private var languages
    @Environment(FirstVoyageService.self) private var voyage
    @Environment(\.scenePhase) private var scenePhase

    init(launch: PrompterLaunch, services: AppServices, forEdit: RecorderForEdit? = nil) {
        self.services = services
        self.forEdit = forEdit
        let model = PrompterViewModel(
            launch: launch,
            library: services.library,
            takes: services.takes,
            preferences: services.preferences,
            profile: services.profile,
            rules: services.rules,
            camera: services.recorderCamera,
            audio: services.audio,
            microphones: services.audio,
            speech: services.prompterSpeech,
            languages: services.languages,
            remote: services.remote,
            watch: services.watch,
            toast: services.toast,
            // The first flight's answers (stubbed in UI tests), the system's otherwise.
            microphone: MicrophoneAccess(isDenied: { services.permissions.microphone() == .denied })
        )
        model.onClipForEdit = forEdit?.onTake
        _viewModel = State(initialValue: model)
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        ZStack {
            if let take = viewModel.reviewingTake {
                TakeReviewView(
                    takeID: take.id,
                    services: services,
                    onRetake: { Task { await viewModel.retake() } },
                    onRecordAgain: { Task { await viewModel.recordNextTake() } },
                    onBack: leaveReview,
                    onSelect: { review($0, fromNeighbor: true) },
                    onDeleted: { next in
                        if let next { review(next) } else { leaveReview() }
                    },
                    // Undo while still in the review: back to the take it put back. Out of the review (its last take was deleted, or
                    // the recorder records again), the take is back in Takes and nothing opens over the camera.
                    onRestored: { restored in
                        guard viewModel.reviewingTake != nil else { return }
                        review(restored)
                    },
                    isTakeInUse: { viewModel.reviewHoldsWork && viewModel.reviewingTake?.id == $0 },
                    // Still on one of the takes just deleted: the review goes to the best one. Closed meanwhile, nothing opens.
                    onDeletedOthers: { best, gone in
                        guard let showing = viewModel.reviewingTake, gone.contains(showing.id) else { return }
                        review(best)
                    },
                    // The same review stays up (Before you edit is open over it).
                    onReplaced: { next in
                        guard let showing = viewModel.reviewingTake else { return }
                        replacedReview = (next.id, reviewIdentity(of: showing).take)
                        viewModel.reviewingTake = next
                    },
                    onRecordPart: { place in Task { await viewModel.recordPart(at: place) } },
                    onOpenScript: { id in
                        presentation.closePrompter()
                        presentation.openScript(id)
                    },
                    launchAction: viewModel.reviewOpensEditor
                        ? .edit : launchActionTaken ? nil : (viewModel.reviewStartsWithPick ? .pickBest : presentation.prompter?.reviewAction),
                    onLaunchActionDone: {
                        launchActionTaken = true
                        viewModel.reviewOpensEditor = false
                    },
                    arrivedFromNeighbor: arrivedFromNeighbor,
                    onBusyChange: { viewModel.reviewHoldsWork = $0 },
                    onEditorRecorderGone: { viewModel.takeDevicesBack() }
                )
                .id(reviewIdentity(of: take))
                // After the first take "Stop when script ends" stopped, once: where to change it (`ScriptEndTip`).
                .overlay(alignment: .bottom) {
                    ScriptEndTipHost { viewModel.sheet = .cameraAtScriptEnd }
                        .padding(.horizontal, 16)
                        .padding(.bottom, ScriptEndTipHost.reviewBarClearance)
                }
                .transition(.opacity)
                // The review takes the recorder's place without a push: VoiceOver is told the screen changed (recording has stopped).
                .onAppear { AccessibilityNotification.ScreenChanged(nil).post() }
            } else {
                // A navigation stack for the recorder's bar (close, Selfie | Studio, the frame chip or Remote), the system's.
                NavigationStack {
                    switch viewModel.mode {
                    case .selfie:
                        SelfieModeView(viewModel: viewModel, onClose: close, onPractice: finishPractice)
                    case .studio:
                        StudioModeView(viewModel: viewModel, onClose: presentation.closePrompter)
                    }
                }
                // The keys and the menu bar's Prompter menu drive the text only while no sheet is over the recorder (Space behind Aa).
                .background { if viewModel.sheet == nil { PrompterKeyCommands { viewModel.handle($0) } } }
                .focusedSceneValue(viewModel.sheet == nil ? viewModel : nil)
            }
        }
        // VoiceOver's escape closes the recorder as ✕ does, cancels a countdown, and never touches a take (`PrompterViewModel.escape`); a take's
        // review answers it itself (its Back), nearer the focus.
        .screenEscape {
            guard viewModel.reviewingTake == nil, viewModel.escape() else { return }
            close()
        }
        // A take keeps the orientation it started in, from the countdown to its end, however it ends (CAM-4).
        .background { OrientationLockProbe(isLocked: viewModel.locksOrientation).accessibilityHidden(true) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { safeAreaBottom = $0 }
        // Where the status bar ends, measured outside the navigation stack (its bar would count too): the lens is estimated from it.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
            viewModel.measured { $0.topInset = top }
        }
        .background(Color.black.ignoresSafeArea())
        #if DEBUG
        .overlay(alignment: .leading) {
            // Asked through accessibility, never touched (`PrompterProbe`): out of the way of the text and the controls.
            if PrompterProbe.isOn { PrompterProbe(viewModel: viewModel).padding(.leading, 30) }
        }
        #endif
        .toastHost()
        .task {
            // Reading a long script must not let the screen sleep.
            ScreenAwake.shared.hold(awakeOwner)
            await viewModel.appear()
        }
        // The main thread's heartbeat, twice a second while Cue is on screen: silent for two seconds, the watchdog reports a freeze.
        .task {
            guard TelemetryManager.watchesPrompterHangs else { return }
            hangWatchdog.start()
            while !Task.isCancelled {
                if UIApplication.shared.applicationState == .active { hangWatchdog.beat(hangState) } else { hangWatchdog.pause() }
                try? await Task.sleep(for: .milliseconds(500))
            }
            hangWatchdog.stop()
        }
        .onDisappear {
            hangWatchdog.stop()
            ScreenAwake.shared.release(awakeOwner)
            Task {
                await viewModel.disappear()
                forEdit?.onGone()
            }
        }
        // The session's camera: the Creator Setup, an accepted recommendation or a change for this take.
        .onChange(of: viewModel.session.camera) {
            Task { await viewModel.cameraSettingsChanged() }
        }
        // Reading a script on the teleprompter, in Studio, Selfie or the first flight's practice, is the first voyage's practice, once it
        // really happened: five seconds playing with the text moving on (`PracticeEvidence`).
        .task(id: viewModel.isPlaying) {
            guard viewModel.isPlaying, viewModel.hasScript, !voyage.progress.done.contains(.practice) else { return }
            let start = (offset: viewModel.engine.offset, at: Date.now)
            while !Task.isCancelled, viewModel.isPlaying {
                try? await Task.sleep(for: .seconds(1))
                if PracticeEvidence.counts(playedFor: Date.now.timeIntervalSince(start.at), advanced: viewModel.engine.offset - start.offset) {
                    voyage.markPracticed()
                    return
                }
            }
        }
        .onChange(of: viewModel.session.prompter.scrollMode) {
            viewModel.scrollModeChanged()
        }
        // Leaving Cue stops a countdown, and so does a call taking the camera: a take never starts unseen.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { hangWatchdog.pause() }
            viewModel.sceneChanged(isActive: phase == .active)
        }
        .onChange(of: viewModel.camera.interruption) {
            viewModel.cameraInterruptionChanged()
        }
        // A deleted take that comes back (Undo) gives the script its place back too, while the text waits where Cue put it.
        .onChange(of: viewModel.takes.takes.count) {
            viewModel.takesChanged()
        }
        // What Aa (or any sheet) changed in the prompter is kept as Settings keeps it, as soon as the sheet closes.
        .cueSheet(item: $viewModel.sheet, onDismiss: viewModel.rememberPrompterSettings) { sheet in
            sheetContent(sheet)
        }
        // After the sheets, so they read the same session.
        .environment(viewModel.session)
    }

    /// What the watchdog says the prompter was doing if it freezes: never the script.
    private var hangState: PrompterHangReport.State {
        PrompterHangReport.State(
            mode: viewModel.reviewingTake == nil ? "\(viewModel.mode)" : "review",
            scrollMode: "\(viewModel.session.prompter.scrollMode)",
            isPlaying: viewModel.isPlaying,
            isRecording: viewModel.isRecording,
            isCountingDown: viewModel.countdown != nil,
            isPlaced: viewModel.placedText != nil
        )
    }

    private func close() {
        if let forEdit { forEdit.onClose() } else { presentation.closePrompter() }
    }

    /// The recorder under the editor holds the screen on by itself: this one closing never lets its hold go.
    private var awakeOwner: String { forEdit == nil ? "prompter" : "prompter.forEdit" }

    /// The practice run's end: the first flight is over, and the prompter either records for real or goes to the studio.
    private func finishPractice(_ outcome: PracticeOutcome) {
        services.onboarding.complete()
        switch outcome {
        case .recordForReal:
            viewModel.leavePractice()
        case .studio:
            presentation.closePrompter()
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: PrompterSheet) -> some View {
        switch sheet {
        case .display:
            AaSettingsSheet(
                mode: viewModel.mode,
                maxHeight: sheetMaxHeight,
                screen: ReadingLinePercent(
                    screenHeight: Double(viewModel.screenMetrics.screen.height), lensY: Double(viewModel.readingMetrics.lensY),
                    recommendedOffset: viewModel.readingMetrics.lensSide == nil ? Double(ReadingLayout.recommendedFrontOffset) : 0
                ),
                networkZone: viewModel.networkSafeZone,
                hasSafeZone: viewModel.session.camera.aspect != .landscape
            )
        case .destination:
            // The Scripts dock's picker: the network of this recording, never the script's.
            DestinationSheet(current: viewModel.platform) { viewModel.setPlatform($0) }
        case .camera:
            CameraSettingsSheet(maxHeight: sheetMaxHeight)
        case .cameraAtScriptEnd:
            CameraSettingsSheet(maxHeight: nil, startsAtScriptEnd: true)
        case .audioInput:
            AudioInputSheet()
        case .recordingSetup:
            RecordingSetupSheet(viewModel: viewModel)
        case .remote:
            RemoteControlSheet()
        case .addScript:
            StartRecordingSheet(
                mode: .attach,
                recent: Array(library.scripts.prefix(StartRecordingSheet.recentLimit)),
                readSeconds: { ReadTime.seconds(for: $0.text) },
                onPick: { viewModel.attach($0) },
                onNewScript: { viewModel.sheet = .newScript }
            )
        case .newScript:
            NewScriptSheet(
                mode: .attach,
                onPaste: pasteAndAttach,
                onImport: { viewModel.sheet = .importScript }
            )
        case .importScript:
            ImportScriptSheet(
                onImported: { document in
                    let script = library.create(
                        title: document.title, text: document.text, platform: profile.profile.defaultPlatform,
                        language: languages.scriptLanguage(forWritten: document.text)
                    )
                    viewModel.attach(script)
                }
            )
        }
    }

    /// Tallest a Selfie sheet may grow while the text window above it stays in sight.
    private var sheetMaxHeight: CGFloat? {
        viewModel.sheetCeiling.map { ScriptPanelClearance.sheetHeight(panelBottom: $0, safeAreaBottom: safeAreaBottom) }
    }

    /// Another take's review takes the place of the one on screen.
    private func review(_ take: Take, fromNeighbor: Bool = false) {
        arrivedFromNeighbor = fromNeighbor
        if replacedReview != nil { (replacedReview, reviewRound) = (nil, reviewRound + 1) }
        viewModel.reviewingTake = take
    }

    /// What tells one review from the next: the take it was opened on.
    private struct ReviewIdentity: Hashable {
        let take: UUID
        let round: Int
    }

    private func reviewIdentity(of take: Take) -> ReviewIdentity {
        ReviewIdentity(take: replacedReview?.take == take.id ? replacedReview?.opened ?? take.id : take.id, round: reviewRound)
    }

    /// Back from a take: to the Takes tab when the review was opened from there or the take has left Cue (saved or shared: the video is
    /// done, and Takes is where it now lives), otherwise to the camera for the next take.
    private func leaveReview() {
        arrivedFromNeighbor = false
        let isDone = viewModel.reviewedVideoIsDone
        if viewModel.openedOnReview {
            presentation.closePrompter()
        } else if isDone {
            presentation.selectedTab = .takes
            presentation.closePrompter()
        } else {
            Task { await viewModel.recordNextTake() }
        }
    }

    private func pasteAndAttach() {
        guard let text = importer.clipboardText() else {
            toast.show(String(localized: "Copy your script first"), kind: .problem)
            return
        }
        let script = library.create(
            title: ScriptTextNormalizer.suggestedTitle(fileName: nil, text: text),
            text: text,
            platform: profile.profile.defaultPlatform,
            language: languages.scriptLanguage(forWritten: text)
        )
        viewModel.attach(script)
    }
}

#if DEBUG
#Preview {
    PrompterView(launch: PrompterLaunch(scriptID: SampleScripts.morningHabits.id, mode: .studio), services: .preview)
        .previewEnvironment()
}
#endif
