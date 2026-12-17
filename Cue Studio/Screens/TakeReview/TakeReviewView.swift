//
//  TakeReviewView.swift
//  Cue Studio
//

import AVFoundation
import StoreKit
import SwiftUI

/// Watch the take (it opens paused), compare it with the video's other takes (swipe), mark the best
/// one, then continue the edit, retake, save or share. The card under the video says where the
/// video is on its way out.
struct TakeReviewView: View {
    @State private var viewModel: TakeReviewViewModel
    let onRetake: () -> Void
    /// "Record again" in Pick your best take: one more take, not this one again.
    let onRecordAgain: () -> Void
    /// Before you edit's Record › on a part not recorded yet: the recorder at its words (`PrompterViewModel.recordPart(at:)`).
    let onRecordPart: (ScriptPlace) -> Void
    let onBack: () -> Void
    /// Another take of the same script, from the strip.
    let onSelect: (Take) -> Void
    /// After deleting: the take to show next, or nil to leave the review.
    let onDeleted: (Take?) -> Void
    /// "From script ›": leaves the review for the script this take was read from.
    let onOpenScript: (UUID) -> Void
    /// Share or Edit asked for by the Takes tab as it opened this review; `onLaunchActionDone` tells
    /// the caller it has been taken, so another take of the video doesn't repeat it.
    var launchAction: ReviewLaunchAction?
    var onLaunchActionDone: () -> Void = {}
    /// Reached by a swipe from another take of the video: "Take 2 of 3" shows for a moment.
    var arrivedFromNeighbor = false
    /// True while the review holds work that leaving would drop (an export, the share sheet, the editor): the prompter refuses a take
    /// asked for from the Apple Watch or Remote meanwhile.
    var onBusyChange: (Bool) -> Void = { _ in }
    /// The recorder its editor opened for one more clip is gone: the prompter takes the camera, the Remote and the Apple Watch back.
    var onEditorRecorderGone: () -> Void = {}

    @State private var flow: ShareFlow
    @State private var playback = ReviewPlayback()
    /// The screen is recorded or mirrored: the video carries Cue's mark on the free plan (`CaptureWatermark`).
    @SceneCaptured private var isSceneCaptured

    /// "Pick your best take", opened by ✦ Suggest best.
    @State private var proposal: BestTakeProposal?
    @State private var editingTake: Take?
    /// The parts the editor puts together as it opens (Before you edit's Edit video); nil opens the take as it is.
    @State private var editingParts: PartsOpening?
    @State private var partsSheet: BeforeYouEditViewModel?
    /// The tool the editor opens on (a notification's "Try it"), for the next time it opens.
    @State private var editingTool: EditorTool?
    /// How the editor was left, acted on once its cover is gone (share, download, ready later).
    @State private var pendingOutcome: EditorOutcome?
    /// Share glows for a few seconds after "Ready, I'll post later".
    @State private var glowsShare = false
    /// Counts the times the editor was left, so the card redraws: an edit left open (a draft) isn't
    /// observable, but it decides "Continue" and the stage.
    @State private var editorVisits = 0
    private let services: AppServices
    @Environment(TakeEditService.self) private var editing
    @Environment(PersonalizationService.self) private var personalization
    @Environment(MilestoneService.self) private var milestones
    @Environment(AppIconService.self) private var appIcon
    @Environment(StoreManager.self) private var store
    @Environment(PresentationService.self) private var presentation
    @Environment(\.requestReview) private var requestReview
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The controls' height under the video at the accessibility text sizes, where they scroll when they don't fit (nil until measured).
    @State private var largeTextPanelHeight: CGFloat?
    /// What the send-off on screen tells besides the networks: the first star, the milestone icon (D4, `FirstCelebration`).
    @State private var sendOff = SendOffMoment()
    /// Pauses by a tap on the video: the pause sign blinks at each (`ReviewPauseFlash`).
    @State private var pauseFlashes = 0
    /// Times the take was made the best here: the star's sparks.
    @State private var bestBursts = 0
    /// Save's ✓, for a moment once the video is in Photos (after "Ready to travel" closes, so it is seen).
    @State private var justSaved = false
    /// Back or another take, asked for while the video exports: it waits for "Cancel export?".
    @State private var exitDuringExport: ReviewExit?
    /// Save or Share, asked for with an edit left open: it waits for "Keep editing" or the finished video's export.
    @State private var exportPastUnfinishedEdit: ReviewExport?
    /// Save or Share, asked for while files the edit names are gone: it waits for "Open editor" or "Remove and export".
    @State private var exportPastMissingMedia: ReviewExport?
    @State private var awaitsSavedCheck = false
    /// The review's "Export options" line (D11).
    @State private var showsExportOptions = false
    /// "Take 2 of 3" under the bar, after a swipe.
    @State private var showsPlace = false

    init(
        takeID: UUID, services: AppServices,
        onRetake: @escaping () -> Void, onRecordAgain: @escaping () -> Void, onBack: @escaping () -> Void,
        onSelect: @escaping (Take) -> Void, onDeleted: @escaping (Take?) -> Void, onRecordPart: @escaping (ScriptPlace) -> Void,
        onOpenScript: @escaping (UUID) -> Void = { _ in },
        launchAction: ReviewLaunchAction? = nil, onLaunchActionDone: @escaping () -> Void = {}, arrivedFromNeighbor: Bool = false,
        onBusyChange: @escaping (Bool) -> Void = { _ in }, onEditorRecorderGone: @escaping () -> Void = {}
    ) {
        let store = services.store
        let languages = services.languages
        let model = TakeReviewViewModel(
            takeID: takeID,
            takes: services.takes,
            quota: services.quota,
            tier: { store.tier },
            exporter: services.reviewExporter,
            photos: services.photos,
            sharing: services.sharing,
            ledger: services.ledger,
            editing: services.editing,
            library: services.library,
            rules: services.rules,
            profile: services.profile,
            preferences: services.preferences,
            drafts: services.drafts,
            toast: services.toast,
            background: services.backgroundExports,
            speechLanguage: { languages.captionRequest(for: $0) },
            likelySpokenLanguages: { languages.likelySpokenLanguages(for: $0) }
        )
        let notifications = services.notifications
        model.onExported = { takeID, saved in Task { await notifications.exportFinished(takeID: takeID, savedToPhotos: saved) } }
        _viewModel = State(initialValue: model)
        _flow = State(initialValue: ShareFlow(
            review: model, queues: services.shareQueue, milestones: services.milestones, library: services.library,
            defaults: services.defaults, toast: services.toast
        ))
        self.services = services
        self.onRetake = onRetake
        self.onRecordAgain = onRecordAgain
        self.onRecordPart = onRecordPart
        self.onBack = onBack
        self.onSelect = onSelect
        self.onDeleted = onDeleted
        self.onOpenScript = onOpenScript
        self.launchAction = launchAction
        self.onLaunchActionDone = onLaunchActionDone
        self.arrivedFromNeighbor = arrivedFromNeighbor
        self.onBusyChange = onBusyChange
        self.onEditorRecorderGone = onEditorRecorderGone
    }

    /// An export running, its share sheet or celebration, the editor, the share flow or "Pick your best take" up.
    private var holdsWork: Bool {
        viewModel.runningAction != nil || viewModel.activity != nil || viewModel.celebration != nil || viewModel.showsShareSheet
            || editingTake != nil || proposal != nil || showsExportOptions
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        // A navigation stack of its own: the top controls are the system's bar, in its Liquid Glass, over the video.
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let take = viewModel.take {
                    video(for: take)
                    chrome(for: take)
                        // Here, not on the stack: one alert per view, and this one can follow "Unfinished edit".
                        .alert(
                            "Missing media",
                            isPresented: Binding(get: { exportPastMissingMedia != nil }, set: { if !$0 { exportPastMissingMedia = nil } }),
                            presenting: exportPastMissingMedia
                        ) { request in
                            Button("Open editor") { viewModel.take.map { openEditor(on: $0) } }
                            if viewModel.canRemoveMissingMedia {
                                Button("Remove and export") { if viewModel.removeMissingMedia() { perform(request) } }
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: { _ in
                            if viewModel.canRemoveMissingMedia {
                                Text("Some photos, videos or sounds in this edit are no longer on this iPhone. Fix them in the editor, or remove them and export.")
                            } else {
                                Text("A clip in this edit is no longer on this iPhone. Replace it in the editor to export.")
                            }
                        }
                } else {
                    ContentUnavailableView("This take was deleted", systemImage: "film")
                }
            }
            .background { reviewKeys }
            .overlay(alignment: .top) {
                if showsPlace, let take = viewModel.take {
                    placeChip(for: take)
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .overlay(alignment: .top) {
                VoyageInPlaceTip(step: .pick, place: .review, isAllowed: showsPickTip) { isDone in
                    pickTip(isDone: isDone)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
            }
            // On the stack, not beside "Cancel export?": one alert per view.
            .alert(
                "Unfinished edit",
                isPresented: Binding(get: { exportPastUnfinishedEdit != nil }, set: { if !$0 { exportPastUnfinishedEdit = nil } }),
                presenting: exportPastUnfinishedEdit
            ) { request in
                Button("Keep editing") { viewModel.take.map { openEditor(on: $0) } }
                if viewModel.hasFinishedEdit {
                    Button("Export last finished version") { run(request) }
                } else {
                    Button("Export original") { run(request) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                if viewModel.hasFinishedEdit {
                    Text("There are unfinished changes. You can keep editing or export the last finished version.")
                } else {
                    Text("There are unfinished changes. You can keep editing or export the original video.")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                if let take = viewModel.take {
                    toolbar(for: take)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let queue = services.shareQueue.pending(forTake: viewModel.takeID), viewModel.celebration == nil {
                ContinuePostingCard(queue: queue) { continueQueue(nil) } onClose: {
                    services.shareQueue.moveRestToLater(takeID: queue.takeID)
                    services.toast.show(String(localized: "Saved · post when you’re ready"))
                }
                .padding(.bottom, 104)
            }
        }
        .alert(
            "Cancel export?",
            isPresented: Binding(get: { exitDuringExport != nil }, set: { if !$0 { exitDuringExport = nil } }),
            presenting: exitDuringExport
        ) { exit in
            Button("Cancel export", role: .destructive) {
                // False when the file got on its way meanwhile: it ends as it would have, and the review shows it.
                if viewModel.cancelExport() { follow(exit) }
            }
            Button("Keep exporting", role: .cancel) {}
        } message: { _ in
            Text("The video won't be saved or shared.")
        }
        // The export ended while the question was open: what it did shows (saved, the share sheet), never a "cancelled".
        .onChange(of: viewModel.runningAction == nil) { _, ended in
            if ended { exitDuringExport = nil }
        }
        .task(id: PlayerKey(takeID: viewModel.takeID, edit: viewModel.take?.edit)) { await runPlayer() }
        // The recording's frame, for the quiet lines and the editor's Done to say the file's real size (606×1080) when a crop makes it smaller.
        .task { await viewModel.loadRecordingFrame() }
        .cueSheet(isPresented: $showsExportOptions) {
            ShareExportOptions(review: viewModel, edit: viewModel.take?.edit)
                // At the accessibility sizes the options can be taller than half the screen: the sheet also goes to full height.
                .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.medium, .large] : [.medium])
                .presentationBackground(Palette.sheetNight)
        }
        // The editor, Pick best and the celebrations answer VoiceOver's escape themselves (Back; Close; Done, which counts the milestone told).
        .cueFullScreenCover(item: $editingTake, onDismiss: handleEditorOutcome, escape: .screenDecides) { take in
            QuickEditView(
                take: take, services: services, opening: editingTool, exportNote: { viewModel.doneExportNote(for: $0) },
                review: viewModel, parts: editingParts, onRecorderGone: onEditorRecorderGone,
                onClose: { outcome in
                    pendingOutcome = outcome
                    editingTool = nil
                    editingParts = nil
                    editingTake = nil
                }
            )
        }
        .beforeYouEdit($partsSheet, onRecord: onRecordPart, onEdit: { opening in
            editingParts = opening
            editingTake = opening.takes.first
        })
        .cueFullScreenCover(item: $proposal, escape: .screenDecides) { proposal in
            PickBestTakeView(
                proposal: proposal,
                onUse: { chosen in
                    viewModel.markBest(chosen)
                    self.proposal = nil
                    if chosen.id != viewModel.takeID { onSelect(chosen) }
                },
                onRecordAgain: {
                    self.proposal = nil
                    onRecordAgain()
                },
                onOpen: { opened in
                    self.proposal = nil
                    if opened.id != viewModel.takeID { onSelect(opened) }
                },
                onClose: { self.proposal = nil }
            )
        }
        .cueFullScreenCover(item: $viewModel.celebration, escape: .screenDecides) { celebration in
            celebrationView(celebration)
                // What is said while it is up ("Shared with TikTok", a failure) shows in front of it, not under it.
                .toastHost(inSheet: true)
        }
        .onAppear {
            presentation.reviewOnScreen = viewModel.takeID
            connectFlow()
            applyLaunchAction()
            announcePlace()
        }
        // An export of a part apart, from any way in (Ready to travel, a queue, the share sheet): the editor, where the parts become one video.
        .onChange(of: viewModel.partsEditRequest) { _, take in
            guard let take else { return }
            viewModel.partsEditRequest = nil
            playback.pause()
            // Through Edit's own way in: Before you edit the first time, so the parts are put together, not this part edited alone.
            openEditor(on: take)
        }
        .onChange(of: viewModel.savesToPhotos) { _, _ in
            awaitsSavedCheck = true
            showSavedCheck()
        }
        .onChange(of: viewModel.celebration == nil) { _, closed in
            showSavedCheck()
            // A calm moment after a video left Cue: Apple's rating prompt, when `ReviewPromptPolicy` allows it (iOS decides if it shows).
            if closed, services.reviewPrompt.isPending {
                services.reviewPrompt.markAsked()
                requestReview()
            }
        }
        .onChange(of: viewModel.exportFailure != nil) { _, failed in
            if failed { services.reviewPrompt.failed() }
        }
        .onChange(of: holdsWork, initial: true) { _, busy in onBusyChange(busy) }
        .onDisappear {
            onBusyChange(false)
            playback.pause()
            keepFirstStarForTakes()
            viewModel.leave()
            if presentation.reviewOnScreen == viewModel.takeID { presentation.reviewOnScreen = nil }
        }
        .modifier(ExportPresentations(viewModel: viewModel, isActive: viewModel.celebration == nil))
        // VoiceOver's escape is Back (asking first while the video exports, as Back does).
        .screenEscape { leave(.back) }
    }

    // MARK: - Video

    private func video(for take: Take) -> some View {
        GeometryReader { proxy in
            let frame = ReviewVideoFrame.size(for: take.outputAspect, in: proxy.size)
            PlayerView(player: playback.player)
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        .overlay {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.35), location: 0),
                    .init(color: .clear, location: 0.25),
                    .init(color: .clear, location: 0.55),
                    .init(color: .black.opacity(0.75), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        // Signed on the free plan while the screen is recorded or mirrored (`CaptureWatermark`); it plays as always.
        .captureWatermarked(isSceneCaptured)
        .contentShape(Rectangle())
        .onTapGesture { tapVideo() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 40).onEnded { drag in
                // A clear horizontal swipe goes to the next (left) or the previous (right) take.
                guard abs(drag.translation.width) > 60, abs(drag.translation.width) > abs(drag.translation.height) * 1.5 else { return }
                leave(.neighbor(drag.translation.width < 0 ? 1 : -1))
            }
        )
    }

    /// Play, while the take is paused: in the middle of the video's free space, above the controls (centred on the whole screen, it sat on
    /// the playhead of a shorter iPhone, like the 15 Pro). Played, it shrinks away; a tap on the video that pauses blinks the pause sign
    /// there (`ReviewPauseFlash`).
    private var playButton: some View {
        ZStack {
            ReviewPauseFlash(trigger: pauseFlashes)
            if !playback.isPlaying {
                Button {
                    Haptics.light()
                    playback.play()
                } label: {
                    Image(systemName: "play.fill").offset(x: 2)
                }
                .buttonStyle(.cueIcon(.glass, diameter: 64))
                .accessibilityLabel(Text("Play"))
                .transition(.scale(scale: 0.55).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.72), value: playback.isPlaying)
    }

    /// Space, ← and → on a keyboard (`ReviewKeyCommands`): off while anything the review holds open is up (an export, the editor, a question).
    private var reviewKeys: some View {
        let isEnabled = viewModel.take != nil && !holdsWork && exitDuringExport == nil && exportPastUnfinishedEdit == nil
            && exportPastMissingMedia == nil
        return ReviewKeyCommands(
            isPlaying: playback.isPlaying, isEnabled: isEnabled, onTogglePlay: tapVideo,
            onPrevious: viewModel.neighbor(-1) == nil ? nil : { leave(.neighbor(-1)) },
            onNext: viewModel.neighbor(1) == nil ? nil : { leave(.neighbor(1)) }
        )
    }

    /// A tap on the video plays it, or pauses it and blinks the pause sign.
    private func tapVideo() {
        if playback.isPlaying {
            playback.pause()
            Haptics.soft()
            pauseFlashes += 1
        } else {
            Haptics.light()
            playback.play()
        }
    }

    /// "Take 2 of 3", for a moment after a swipe.
    private func placeChip(for take: Take) -> some View {
        let siblings = viewModel.siblings
        let index = (siblings.firstIndex { $0.id == take.id } ?? 0) + 1
        return Text("Take \(index) of \(siblings.count)")
            .cueFont(.footnote, weight: .semibold)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
            .allowsHitTesting(false)
    }

    // MARK: - Chrome

    private func toolbar(for take: Take) -> ReviewToolbar {
        ReviewToolbar(
            take: take,
            placeLabel: viewModel.placeLabel(for: take),
            onBack: { leave(.back) },
            onToggleBest: {
                if !take.isBest {
                    HapticPatterns.playBestTake()
                    bestBursts += 1
                }
                viewModel.toggleBest()
            },
            // Gone at once, with 4 s of Undo in the toast (04 · F4): no question first.
            onDelete: {
                playback.pause()
                onDeleted(viewModel.delete())
            },
            onPrevious: viewModel.neighbor(-1) == nil ? nil : { leave(.neighbor(-1)) },
            onNext: viewModel.neighbor(1) == nil ? nil : { leave(.neighbor(1)) },
            onSuggest: viewModel.offersBestSuggestion && viewModel.runningAction == nil ? { suggestBest() } : nil,
            bestBursts: bestBursts,
            isExporting: viewModel.runningAction != nil
        )
    }

    /// The video's free space with Play in it, and the controls under it. At the accessibility text sizes the controls grow with the text
    /// (the tiles two by two, the title and the stages on more lines) and scroll, over their scrim, when they are taller than the screen leaves
    /// them; the free space keeps at least its 80 pt.
    private func chrome(for take: Take) -> some View {
        _ = editorVisits
        return VStack(spacing: 0) {
            // The free space above the controls (clear, so a tap still reaches the video): Play sits in its middle.
            Color.clear
                .frame(minHeight: 80)
                .overlay { playButton }
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    controls(for: take)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { largeTextPanelHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: largeTextPanelHeight ?? .infinity)
                .layoutPriority(1)
                .background { controlsScrim }
                .accessibilityIdentifier("review.controls")
            } else {
                controls(for: take)
                    .background { controlsScrim }
            }
        }
    }

    /// The panel reads over any video: the scrim is full under it and fades out above it, over the free space.
    private var controlsScrim: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, Palette.Takes.reviewPanelScrim], startPoint: .top, endPoint: .bottom).frame(height: 56)
            Palette.Takes.reviewPanelScrim
        }
        .padding(.top, -56)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
    }

    /// The scrubber, what the take is, the actions, the export's cards and the line under Share.
    private func controls(for take: Take) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReviewScrubber(readProgress: { playback.progress }, duration: take.duration, onSeek: { playback.seek(to: $0, of: take.duration) })
                // Playing, the pause is a tap on the video, which VoiceOver doesn't reach: the playhead offers it.
                .accessibilityAction(named: playback.isPlaying ? Text("Pause") : Text("Play")) { tapVideo() }
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 0.5).padding(.top, 14)
            ReviewInfoPanel(
                take: take, stage: viewModel.stage, lengthFit: viewModel.lengthFit, scriptVersion: viewModel.scriptVersionLabel,
                dotColor: themeColor(of: take), parts: viewModel.partsState
            )
                .padding(.top, 20)
            ReviewActionBar(
                runningAction: viewModel.runningAction, parts: viewModel.partsState, onNextPart: onRecordAgain,
                glowsShare: glowsShare,
                justSaved: justSaved,
                editTitle: viewModel.hasOpenEdit ? String(localized: "Continue") : String(localized: "Edit"),
                onEdit: {
                    playback.pause()
                    openEditor(on: take)
                },
                // An imported video wasn't recorded here: nothing to record again.
                onRetake: take.isImported ? nil : onRetake,
                onSave: { export(.save) },
                onScript: take.scriptID.map { id in { playback.pause(); onOpenScript(id) } },
                onShare: { export(.share) }
            )
            .padding(.top, 22)
            if let progress = viewModel.exportProgress {
                ExportProgressCard(progress: progress, mode: viewModel.exportMode).padding(.top, 10)
            } else if let failure = viewModel.exportFailure {
                ExportFailedCard(
                    failure: failure, onRetry: { Task { await viewModel.retryFailedExport() } }, onClose: viewModel.dismissExportFailure
                )
                .padding(.top, 10)
            } else if viewModel.exportStopped {
                ExportStoppedCard(onSave: { export(.save) }, onClose: viewModel.dismissStoppedExport).padding(.top, 10)
            }
            if viewModel.photosDenied {
                PhotosDeniedCard { viewModel.photosDenied = false }.padding(.top, 10)
            }
            if viewModel.arePartsApart {
                // A part stays in Cue (decision A): nothing to export or count until the parts are one video.
                Text("Kept in Takes")
                    .textCase(.uppercase)
                    .monoFont(size: 10.5, weight: .heavy)
                    .foregroundStyle(Palette.ink2)
                    .frame(minHeight: Metrics.hitTarget)
                    .accessibilityIdentifier("review.keptInTakes")
            } else {
            ReviewExportFooter(
                label: viewModel.exportLabel, showsGoPro: viewModel.exportsLeft != nil,
                later: services.shareQueue.later(forTake: viewModel.takeID).first?.network,
                onLater: { continueQueue(services.shareQueue.later(forTake: viewModel.takeID).first?.network) },
                left: viewModel.exportsLeft, total: viewModel.freeExportLimit,
                // The calm Pro is for when the free exports are gone; with some left it is just browsing.
                onGoPro: { viewModel.paywall = viewModel.exportsExhausted ? .export : .profile }
            )
            .padding(.top, 4)
            // Save goes straight to Photos: what it is made with is one quiet tap away, the same options as Share's (D11).
            ExportOptionsLine(summary: viewModel.outputSummary(for: (viewModel.videoTake ?? take).edit), identifier: "review.exportOptions") {
                playback.pause()
                showsExportOptions = true
            }
            .frame(maxWidth: .infinity)
            .disabled(viewModel.runningAction != nil)
            }
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 6)
    }

    /// The colour of the take's theme (the dot before its title), amber without one.
    private func themeColor(of take: Take) -> Color {
        let topic = services.library.scripts.first { $0.id == take.scriptID }?.topic
        guard let topic, let index = universeTopics.firstIndex(where: { $0.id == topic }) else { return Palette.World.warm }
        return OnboardingTopic.color(at: index)
    }

    // MARK: - Takes

    /// Swipe or the chip: another take of the same video, paused.
    /// Save or Share. With an edit left open that would change the video, "Unfinished edit" asks first: they export the finished video
    /// (or the recording, when no edit was ever finished), never the draft.
    private func export(_ request: ReviewExport) {
        // A part apart never leaves alone: the view model says so and asks for the editor (`partsEditRequest`).
        if viewModel.refusesAPart() { return }
        guard viewModel.hasUnfinishedEdit else { return run(request) }
        playback.pause()
        exportPastUnfinishedEdit = request
    }

    /// The export asked for, once nothing it names is gone: "Missing media" asks first, never a black stretch nobody chose.
    private func run(_ request: ReviewExport) {
        guard viewModel.missingMedia.isEmpty else {
            playback.pause()
            exportPastMissingMedia = request
            return
        }
        perform(request)
    }

    private func perform(_ request: ReviewExport) {
        switch request {
        case .save: Task { await viewModel.save() }
        case .share: shareToUniverse()
        }
    }

    /// A way out of the review (Back, another take). While the video exports, "Cancel export?" asks first; once the file is on its way
    /// (`isDelivering`) it can't be called back, so nothing is asked and the way out waits: it ends in a moment, and says so. Leaving Cue
    /// is not a way out: the export goes on.
    private func leave(_ exit: ReviewExit) {
        guard viewModel.runningAction != nil else { return follow(exit) }
        guard viewModel.canCancelExport else { return }
        exitDuringExport = exit
    }

    private func follow(_ exit: ReviewExit) {
        switch exit {
        case .back: onBack()
        case .neighbor(let offset): selectNeighbor(offset)
        }
    }

    private func selectNeighbor(_ offset: Int) {
        guard let next = viewModel.neighbor(offset) else { return }
        Haptics.selection()
        playback.pause()
        onSelect(next)
    }

    /// The editor's Done question, answered: share opens "Share to", download saves to Photos (and
    /// counts as an export), ready later makes Share glow, and not yet or back change nothing here.
    private func handleEditorOutcome() {
        editorVisits += 1
        guard let outcome = pendingOutcome else { return }
        pendingOutcome = nil
        switch outcome {
        case .share:
            shareToUniverse()
        case .download:
            Task { await viewModel.save() }
        case .ready:
            glowsShare = true
            Task {
                try? await Task.sleep(for: .seconds(4))
                glowsShare = false
            }
        case .notYet, .back:
            break
        }
    }

    /// Edit: the take alone as always, Before you edit the first time a video in parts is put together, else the take holding its edit.
    private func openEditor(on take: Take) {
        switch viewModel.editEntry(for: take) {
        case .beforeYouEdit(let parts): partsSheet = viewModel.beforeYouEdit(parts)
        case .alone(let take), .together(let take): editingTake = take
        }
    }

    /// The Takes tab's Share or Edit, once, as the review opens.
    private func applyLaunchAction() {
        guard let launchAction, let take = viewModel.take else { return }
        onLaunchActionDone()
        switch launchAction {
        case .share: export(.share)
        case .continueQueue: continueQueue(nil)
        case .postLater(let network): continueQueue(network)
        case .edit: openEditor(on: take)
        case .editTool(let tool):
            openEditor(on: take)
            if editingTake != nil { editingTool = tool }
        case .pickBest: suggestBest()
        }
    }

    @ViewBuilder
    private func celebrationView(_ celebration: ExportCelebration) -> some View {
        switch celebration {
        case .readyToTravel(let video):
            ReadyToTravelView(video: video, review: viewModel, flow: flow, onClose: { viewModel.celebration = nil })
                .modifier(ShareFlowPresentations(flow: flow, review: viewModel))
                .modifier(ExportPresentations(viewModel: viewModel, isActive: flow.step == nil))
        case .sentOff(let video, let networks):
            SendOffView(
                video: video, networks: networks, snapshot: sentOffSnapshot(), moment: sendOff,
                iconAvailable: sendOff.icon.map { !$0.needsPro || store.tier.isPro } ?? true,
                onShareAgain: { endSendOff(then: .shareAgain(video)) },
                // The same ending as Done: the milestone it told counts as told, and the gate knows a celebration played.
                onUniverse: { endSendOff(then: .universe) },
                onDone: { endSendOff(then: .stay) },
                onUseIcon: { useSendOffIcon() }
            )
        }
    }

    // MARK: - Share to universe

    /// The yellow button: the file is made (nothing leaves Cue, nothing is counted), "Ready to travel" comes up, and the networks with it.
    private func shareToUniverse() {
        playback.pause()
        Task {
            await viewModel.render()
            guard case .readyToTravel(let video)? = viewModel.celebration else { return }
            try? await Task.sleep(for: .milliseconds(550))
            flow.openPicker(with: video)
        }
    }

    /// "Continue posting" and "POST TO LINKEDIN LATER": the queue picks up where it was.
    private func continueQueue(_ network: ShareDestination?) {
        playback.pause()
        Task { await flow.resume(network) }
    }

    /// What the flow tells the review: the send-off when the networks are done, the editor when the creator wants to edit first.
    private func connectFlow() {
        flow.onFinished = { video, networks in
            // Celebrations off: no send-off, and the milestone stays due for the next one that plays.
            guard personalization.celebrations else {
                viewModel.celebration = nil
                return
            }
            let isFirstVideo = viewModel.take.map { !$0.isImported } == true
                && FirstCelebration.recordedVideos(in: services.takes.takes) == 1
            sendOff = FirstCelebration.sendOff(
                firstStarShown: services.onboarding.firstStarShown, isFirstVideo: isFirstVideo,
                confirmedPosts: milestones.shares, dueMilestone: milestones.dueMilestone
            )
            if sendOff.isFirstStar { services.onboarding.markFirstStarShown() }
            // From "Ready to travel" to the send-off without the cover sliding down and up again: both are the same night.
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { viewModel.celebration = .sentOff(video, networks) }
        }
        flow.onEditFirst = {
            viewModel.celebration = nil
            playback.pause()
            viewModel.take.map { openEditor(on: $0) }
        }
    }

    /// The year's universe with the shares just confirmed in it.
    private func sentOffSnapshot() -> UniverseSnapshot {
        let videos = UniverseVideo.resolve(
            records: milestones.records, takes: services.takes.takes, scripts: services.library.scripts, fallbackDate: milestones.firstShareDate ?? .now
        )
        return UniverseSnapshot(videos: videos, year: UniverseYears.current(), topics: universeTopics)
    }

    /// After a swipe, "Take 2 of 3" shows for a moment.
    private func announcePlace() {
        guard arrivedFromNeighbor, viewModel.siblings.count > 1 else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showsPlace = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.4))
            withAnimation(.easeOut(duration: 0.3)) { showsPlace = false }
        }
    }

    /// Save's ✓ once the video is in Photos, when nothing covers the screen ("Ready to travel" opens after a save): a light tap, then
    /// back to Save after a moment.
    private func showSavedCheck() {
        guard awaitsSavedCheck, viewModel.celebration == nil else { return }
        awaitsSavedCheck = false
        Haptics.light()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.62)) { justSaved = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation(.easeOut(duration: 0.3)) { justSaved = false }
        }
    }

    // MARK: - The first voyage

    /// The voyage's fourth step: keep the best take. Not over the editor or a celebration.
    private var showsPickTip: Bool {
        viewModel.take != nil && editingTake == nil && viewModel.celebration == nil
    }

    /// The take on screen, when it has siblings to compare with ("Compare" opens "Pick the best take"); never the parts of a video.
    private var comparableTake: Take? {
        guard let take = viewModel.take else { return nil }
        let siblings = services.takes.siblings(of: take)
        guard siblings.count > 1, TakeParts(video: siblings, script: nil)?.isInParts != true else { return nil }
        return take
    }

    private func pickTip(isDone: Bool) -> some View {
        VoyageTipCard(
            step: .pick, title: VoyageStep.pick.tipTitle(), message: VoyageStep.pick.tipMessage(),
            primary: comparableTake.map { _ in
                (VoyageStep.pick.tipAction(canCompare: true), {
                    services.voyage.tipActed(.pick, at: .review)
                    suggestBest()
                })
            },
            isDone: isDone,
            onClose: { withAnimation(.smooth(duration: 0.25)) { services.voyage.closeTip(.pick, at: .review) } }
        )
    }

    /// The review is left without a confirmed post: the first video's star waits for Takes, where it lights on its card (D4: no full screen;
    /// the send-off tells it when the post is confirmed right away).
    private func keepFirstStarForTakes() {
        guard let take = viewModel.take else { return }
        let onboarding = services.onboarding
        let facts = FirstCelebration.LeavingFacts(
            flightDone: onboarding.isCompleted, firstStarShown: onboarding.firstStarShown, celebrations: personalization.celebrations,
            takeIsImported: take.isImported, recordedVideos: FirstCelebration.recordedVideos(in: services.takes.takes),
            confirmedPosts: milestones.shares
        )
        if FirstCelebration.takesKeepsFirstStar(facts) { onboarding.keepFirstStar(for: take.id) }
    }

    /// The creator's topics, as the worlds around them.
    private var universeTopics: [OnboardingTopic] {
        let profile = services.profile.profile
        return Array((profile.niches.map(OnboardingTopic.niche) + profile.customTopics.map(OnboardingTopic.custom)).prefix(OnboardingTopic.limit))
    }

    /// Every way out of the send-off (Done, the universe's link, Share again, Go Pro) ends it the same way: the milestone it showed counts as
    /// told, and the gate knows a celebration played (`GuidanceGate`); then the way out goes on. What comes up after it (the share sheet, Pro)
    /// waits for the cover to leave: a view can't present while another cover leaves.
    private func endSendOff(then exit: SendOffExit) {
        if let milestone = sendOff.milestone { milestones.markCelebrated(milestone) }
        viewModel.celebration = nil
        services.guidance.celebrated()
        switch exit {
        case .stay:
            break
        case .universe:
            // Out of the review first: leaving a shared take picks Takes, and the universe is what was asked for. In the camera, the camera
            // closes: its back retakes a take it can't count as shared (TikTok's app opened from the share sheet proves nothing), which would
            // bring the camera back over Profile.
            if services.presentation.prompter != nil { services.presentation.closePrompter() } else { onBack() }
            services.presentation.selectedTab = .profile
        case .shareAgain(let video):
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                viewModel.share(video)
            }
        case .pro:
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                viewModel.paywall = .profile
            }
        }
    }

    /// "Use it" on the send-off's icon row: the icon changes and the row says "In use"; an icon that comes with Pro ends the send-off for Pro.
    private func useSendOffIcon() {
        guard let icon = sendOff.icon else { return }
        guard !icon.needsPro || store.tier.isPro else { return endSendOff(then: .pro) }
        Task { await appIcon.choose(icon) }
    }

    /// Opens "Pick your best take" with Cue's suggestion.
    private func suggestBest() {
        guard let found = viewModel.bestProposal() else { return }
        playback.pause()
        proposal = found
    }

    // MARK: - Playback

    /// Reloads the player when the take changes or is edited.
    /// What a tap exports (`export`).
    private enum ReviewExport {
        case save
        case share
    }

    /// Where a way out of the send-off goes (`endSendOff`).
    private enum SendOffExit {
        case stay
        case universe
        case shareAgain(ExportedVideo)
        case pro
    }

    /// Where a way out of the review goes (`leave`).
    private enum ReviewExit {
        case back
        case neighbor(Int)
    }

    private struct PlayerKey: Equatable {
        let takeID: UUID
        let edit: TakeEdit?
    }

    private func runPlayer() async {
        playback.pause()
        guard let url = viewModel.videoURL else { return }
        if let edit = viewModel.take?.edit, let item = try? await editing.previewItem(forVideoAt: url, edit: edit) {
            playback.load(item)
        } else {
            playback.load(AVPlayerItem(url: url))
        }
        guard !Task.isCancelled else { return }
        // Opens paused: the play button starts it.
        await playback.follow { viewModel.take?.duration ?? 0 }
    }
}
