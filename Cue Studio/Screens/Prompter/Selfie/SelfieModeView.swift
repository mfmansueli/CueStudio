//
//  SelfieModeView.swift
//  Cue Studio
//

import SwiftUI

/// The camera first, in layers that never reach the video: the recorded frame (darkened outside),
/// the platform's safe zone, the text window and the reading line, then the controls. The line sits
/// just under the lens and the text scrolls past it; the window follows the line.
struct SelfieModeView: View {
    let viewModel: PrompterViewModel
    let onClose: () -> Void
    /// The practice's two ways out (the first flight): record for real, or go to the studio.
    var onPractice: (PracticeOutcome) -> Void = { _ in }

    @Environment(SessionSetupService.self) private var session
    @Environment(AudioInputManager.self) private var audio
    /// The first voyage: until the first video is shared, a part's card also offers its take (`ContinuationLine.onWatch`).
    @Environment(FirstVoyageService.self) private var voyage: FirstVoyageService?
    /// A finger is on the window's corner: the window follows it right away instead of gliding.
    @State private var isResizingWindow = false
    /// The practice's card bottom and buttons top, measured: the free plan's mark goes between them while the screen is
    /// recorded (`CaptureWatermark`).
    @State private var practiceCardBottom: CGFloat?
    @State private var practiceBarTop: CGFloat?
    /// A finger moving the text through the picture while the take records (the area that brings the bar back sits over the text).
    @State private var dragTranslation: CGFloat = 0
    /// Back to rest when the drag ends or the system takes it away (`onEnded` misses that), so the text never waits for a lost finger.
    @GestureState private var fingerDown = false

    var body: some View {
        let geometry = viewModel.frameGeometry
        ZStack {
            cameraLayers(geometry)
            if viewModel.showsCompactBar {
                // Anywhere on the picture brings the whole bar back for a few seconds.
                // It covers the text too, so a finger dragging on it moves the text, as on the text itself (owner, 17/12/2026: mid-take the
                // text wouldn't follow a finger).
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // While "Stop when script ends" counts, a tap anywhere keeps the take recording (`ScriptEndLine`).
                        viewModel.keepRecordingPastTheEnd()
                        viewModel.bar.expand()
                    }
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .updating($fingerDown) { _, down, _ in down = true }
                            .onChanged { value in
                                viewModel.drag(by: value.translation.height - dragTranslation)
                                dragTranslation = value.translation.height
                            }
                            .onEnded { _ in
                                dragTranslation = 0
                                viewModel.dragEnded()
                            }
                    )
                    .onChange(of: fingerDown) { _, down in
                        guard !down else { return }
                        dragTranslation = 0
                        viewModel.dragEnded()
                    }
                    .accessibilityElement()
                    // What it does, for VoiceOver; Voice Control also takes the hint the bar shows.
                    .accessibilityLabel(Text("Show controls"))
                    .accessibilityInputLabels([Text("Show controls"), Text("Tap the screen for controls")])
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("prompter.showControlsArea")
                    .ignoresSafeArea()
            }
            controls
            if let countdown = viewModel.countdown {
                CountdownOverlay(value: countdown, onCancel: { Task { await viewModel.recordButtonTapped() } })
                .transition(.opacity)
            }
        }
        // Close, Selfie | Studio and the frame chip are the system's navigation bar (`SelfieTopBar`), clear over the camera. The practice
        // has its own top bar, placed from the screen's edges.
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbarVisibility(viewModel.isPractice ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            if !viewModel.isPractice {
                SelfieTopBar(viewModel: viewModel, onClose: onClose)
            }
        }
    }

    // MARK: - Layers

    private func cameraLayers(_ geometry: FrameGeometry) -> some View {
        ZStack {
            // The practice records nothing: the camera covers the whole screen, with no frame, grid or safe zone.
            let screen = viewModel.screenMetrics.screen
            let sensorRect = FrameGeometry.sensorRect(
                in: screen, fillsScreen: session.fillsScreen, landscape: viewModel.screenMetrics.cameraImageIsLandscape
            )
            CameraBackdrop(
                sensorRect: viewModel.isPractice ? CGRect(origin: .zero, size: screen) : sensorRect,
                onVideoRectChange: { rect in viewModel.cameraImageMoved(to: rect) },
                fillsScreen: viewModel.isPractice,
                captureMarkY: captureMarkY
            )
            if session.camera.showsGrid, !viewModel.isPractice {
                GridOverlay(frame: geometry.frameRect)
            }
            if !viewModel.isPractice {
                FrameGuideOverlay(frame: geometry.frameRect)
            }
            if !viewModel.isPractice, viewModel.showsSafeZone, let zone = viewModel.safeZone,
               let content = viewModel.safeZoneContentRect {
                let readable = CGRect(
                    x: 0, y: 0, width: screen.width,
                    height: min(screen.height, viewModel.screenMetrics.toolbarTop, viewModel.screenMetrics.cardTop ?? .infinity)
                )
                SafeZoneOverlay(frame: geometry.frameRect, content: content, label: zone.overlayLabel, visible: readable)
                    .animation(.smooth(duration: 0.45), value: readable.height)
                    .transition(.opacity)
            }
            if viewModel.hasScript {
                let layout = viewModel.readingLayout
                textWindow(layout)
                // The pinch's edge sits under the handles: the corner and the line's handle keep their own touches.
                if !viewModel.isRecording, !viewModel.isPractice, viewModel.sheet == nil {
                    ReadingLinePinch(viewModel: viewModel, layout: layout)
                }
                if viewModel.showsTextWindowHandle, !viewModel.isPractice {
                    TextWindowResizeHandle(viewModel: viewModel, layout: layout, isResizing: $isResizingWindow)
                }
                // The practice's line lies under the dim until the creator is counted in (the board).
                if session.prompter.showsGuide, !(viewModel.isPractice && viewModel.practiceStage.isWaiting) {
                    ReadingLineLayer(
                        layout: layout,
                        showsTag: viewModel.sheet == .display,
                        showsHandle: !viewModel.isPlaying && !viewModel.isRecording && !viewModel.isPractice,
                        level: { viewModel.followsSpeech ? viewModel.voiceLevel : nil },
                        showsParticles: viewModel.isPlaying,
                        isCalm: viewModel.isRecording,
                        onMove: { viewModel.moveReadingLine(toY: $0) },
                        onNudge: { viewModel.nudgeReadingLine(by: $0) }
                    )
                }
            }
        }
        // Measured inside `ignoresSafeArea`: outside it the size is the safe area's, not the screen's.
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            viewModel.screenMeasured(size)
        }
        // Where the front camera is: beside the screen on an iPad with it on the long edge, upright and full screen (owner, 23/11/2026).
        .background {
            SceneOrientationReader { orientation, fillsScreen in
                let side = fillsScreen ? FrontCameraPlacement.current.side(in: orientation) : nil
                viewModel.measured { $0.lensSide = side }
            }
            .accessibilityHidden(true)
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: viewModel.showsSafeZone)
    }

    /// The middle of the camera left free between the text (the practice's card) and the controls, in screen points: where
    /// the free plan's mark goes while the screen is recorded, never under the text window or the buttons.
    private var captureMarkY: CGFloat {
        let metrics = viewModel.screenMetrics
        let top: CGFloat
        let bottom: CGFloat
        if viewModel.isPractice {
            top = practiceCardBottom ?? viewModel.readingLayout.windowRect.maxY
            bottom = practiceBarTop ?? metrics.screen.height
        } else {
            top = viewModel.hasScript ? viewModel.readingLayout.windowRect.maxY : metrics.topBarBottom
            bottom = metrics.toolbarTop
        }
        return ((top + max(top, bottom)) / 2).rounded()
    }

    /// Dark enough to read over any background, with the camera optionally blurred behind the text.
    /// Both only change the preview, never the recording.
    private func textWindow(_ layout: ReadingLayout) -> some View {
        var settings = session.prompter.heldToSelfie
        let isPractice = viewModel.isPractice
        // The practice reads at the board's 24 pt, a box of five lines, whatever size the creator uses later.
        if isPractice { settings.size = 24 }
        // The practice's box is rounder (28 pt) and darker, and the text recedes (5 pt of blur) until the creator is counted in.
        let shape = RoundedRectangle(cornerRadius: isPractice ? 28 : Metrics.cardRadius, style: .continuous)
        let rect = layout.windowRect
        return PrompterTextView(
            viewModel: viewModel,
            settings: settings,
            viewportHeight: rect.height,
            castsShadow: true,
            guideOffset: layout.lead,
            drawsGuide: false,
            fadesReadText: true
        )
        .blur(radius: isPractice && viewModel.practiceStage.isWaiting ? 5 : 0)
        .animation(.easeOut(duration: 0.4), value: viewModel.practiceStage.isWaiting)
        .background {
            ZStack {
                let blur = CameraBlurLevel(amount: isPractice ? 0.6 : settings.cameraBlur)
                if blur != .off {
                    Rectangle().fill(.ultraThinMaterial).opacity(blur.strength)
                }
                Rectangle().fill(Color.black.opacity(isPractice ? 0.5 : settings.backgroundOpacity))
            }
        }
        .overlay {
            if !isPractice { PrompterTextOverlays(viewModel: viewModel) }
        }
        .overlay {
            if isPractice { PracticeBoxOverlay(stage: viewModel.practiceStage, onPlay: { viewModel.beginPracticeReading() }) }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Palette.Camera.panelBorder, lineWidth: 0.5))
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .animation(isResizingWindow ? nil : .smooth(duration: 0.3), value: rect)
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        if viewModel.isPractice { practiceControls } else { recorderControls }
    }

    /// The practice's top bar, what moves the text (under the box), the card and the two ways on, placed from the screen's edges as the board
    /// has them (the box is at 100 pt, the voice's capsule 6 pt under it, the card 8 pt under that, the buttons 36 pt above the bottom).
    private var practiceControls: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                PracticeTopBar().frame(height: 32).padding(.top, 56)
                PracticeVoiceStatus(
                    voice: viewModel.practiceVoice, isReading: viewModel.practiceStage == .reading, isListening: viewModel.isVoiceActive,
                    level: { viewModel.voiceLevel }
                )
                .padding(.top, viewModel.readingLayout.windowRect.maxY + 6)
                PracticeMessageCard(stage: viewModel.practiceStage, voice: viewModel.practiceVoice)
                    .padding(.horizontal, 16)
                    .padding(.top, viewModel.readingLayout.windowRect.maxY + 58)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { practiceCardBottom = $0 }
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    PracticeBottomBar(viewModel: viewModel, onChoose: onPractice)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { practiceBarTop = $0 }
                        .padding(.bottom, 36)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .ignoresSafeArea()
    }

    private var recorderControls: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            cardsOverTheControls
            SelfieControlPanel(viewModel: viewModel)
                .padding(.horizontal, 10)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
                    viewModel.measured { $0.toolbarTop = top }
                }
        }
        .animation(.spring(duration: 0.3), value: viewModel.showsStopWarning)
        .animation(.spring(duration: 0.3), value: viewModel.showsRecommendation)
        .animation(.easeOut(duration: 0.25), value: viewModel.continuationNote)
        .animation(.easeOut(duration: 0.25), value: viewModel.partsNote)
        // The controls start under the navigation bar: that is where the text window may begin.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
            viewModel.measured { $0.topBarBottom = top }
        }
        // The panel ends as low as Scripts' tab bar, inside the Home Indicator's strip.
        .floatingBottomBarPlacement()
    }

    /// The frame's caption, the recommendation, the storage line, where the text goes on from and the notices over the controls. Their top,
    /// while any shows, is where the text window and the safe zone's caption end (`SelfieScreenMetrics.cardTop`): nothing over the controls
    /// covers the words or the caption.
    private var cardsOverTheControls: some View {
        VStack(spacing: 0) {
            // A frame that leaves part of the camera out says so, first over the controls: it always has its room there.
            if session.camera.aspect != .portrait, !viewModel.isPractice {
                FrameMaskCaption(aspect: session.camera.aspect)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
            if viewModel.showsRecommendation, let recommendation = viewModel.session.recommendation {
                SetupRecommendationCard(
                    recommendation: recommendation,
                    changes: viewModel.recommendationChanges,
                    onUseRecommended: { viewModel.useRecommendedSetup() },
                    onKeepAsIs: { viewModel.keepAsIs() }
                )
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
                .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
            }
            // Little room left on the iPhone: a quiet line over the controls, never a pop-up ("About 9 min left in 4K").
            if let notice = viewModel.storageNotice {
                StorageNotice(text: notice)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
            if viewModel.continuationNote != nil || viewModel.partsNote != nil {
                ContinuationLine(
                    note: viewModel.continuationNote, partsNote: viewModel.partsNote, parts: viewModel.partsInCamera,
                    onBackToTheTop: { viewModel.rewind() }, onRedo: { viewModel.redoThisPart() }, onDone: { viewModel.editTheVideo() },
                    onWatch: voyage?.isActive == true && voyage?.progress.isComplete == false ? { viewModel.openLastTake() } : nil
                )
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
            if !audio.isMicrophoneAllowed, !viewModel.isPractice, !viewModel.isRecording {
                MicrophoneNeededCard()
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
            if viewModel.showsStopWarning, let title = viewModel.stopWarningTitle, let message = viewModel.stopWarningMessage {
                StopWarningCard(
                    title: title,
                    message: message,
                    onStop: { Task { await viewModel.stopAnyway() } },
                    onKeepGoing: { viewModel.keepRecording() }
                )
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
                .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in
            viewModel.measured { $0.cardTop = rect.height > 0 ? rect.minY - ReadingLayout.cardGap : nil }
        }
    }
}

#if DEBUG
#Preview {
    let viewModel = PrompterViewModel.preview()
    SelfieModeView(viewModel: viewModel, onClose: {})
        .environment(viewModel.session)
        .previewEnvironment()
}
#endif
