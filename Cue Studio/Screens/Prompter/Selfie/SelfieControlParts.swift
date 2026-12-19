//
//  SelfieControlParts.swift
//  Cue Studio
//

import SwiftUI

/// The Selfie panel's controls as separate pieces, which the sheet (`SelfieControlSheet`) arranges.
@MainActor
struct SelfieControlParts {
    let viewModel: PrompterViewModel
    let session: SessionSetupService
    let audio: AudioInputManager

    // MARK: - Reading

    var modePicker: some View {
        ScrollModePicker(selection: session.prompter.scrollMode) { viewModel.setScrollMode($0) }
    }

    /// ⤒: back to the top; once the video has a take, a menu that also starts another video of the script (`startNewVideo`).
    @ViewBuilder
    var rewindButton: some View {
        if viewModel.offersNewVideo {
            Menu {
                Button { viewModel.rewind() } label: {
                    Text("Back to the top")
                    Text("Redo the start of this video")
                }
                Button { viewModel.startNewVideo() } label: {
                    Text("New video")
                    Text("Same script, a separate video")
                }
                .accessibilityIdentifier("prompter.newVideo")
            } label: {
                Image(systemName: "arrow.up.to.line")
            }
            .menuStyle(.button)
            .glassIconButton()
            .accessibilityLabel(Text("Back to the top"))
            .accessibilityIdentifier("prompter.topMenu")
        } else {
            Button { viewModel.rewind() } label: { Image(systemName: "arrow.up.to.line") }
                .glassIconButton()
                .accessibilityLabel(Text("Back to the top"))
        }
    }

    var playButton: some View {
        Button { viewModel.togglePlay() } label: {
            // A label with its words, shown as the symbol: the bare symbol was a second element VoiceOver stopped on, beside the button.
            Label {
                Text(viewModel.isPlaying ? "Pause" : "Play")
            } icon: {
                Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                    .symbolSwap(value: viewModel.isPlaying)
            }
            .labelStyle(.iconOnly)
        }
        .glassIconButton()
        .accessibilityLabel(Text(viewModel.isPlaying ? "Pause" : "Play"))
        .accessibilityIdentifier("prompter.playButton")
    }

    var displayButton: some View {
        Button { viewModel.sheet = .display } label: {
            Text("Aa").cueFont(15, weight: .semibold)
        }
        .glassIconButton()
        .accessibilityLabel(Text("Display settings"))
        .accessibilityIdentifier("prompter.displayButton")
    }

    /// The speed (Steady) or what Voice Following is doing (Voice).
    @ViewBuilder
    var speedBlock: some View {
        if session.prompter.scrollMode == .voice {
            VoiceLevelReader(viewModel: viewModel) { level in
                VoiceIndicator(
                    level: level, isListening: viewModel.isPlaying && viewModel.isVoiceActive,
                    status: viewModel.voiceFollowStatus, speedLabel: session.prompter.speedLabel
                )
            }
        } else {
            SpeedSlider(speed: session.prompter.speed, onChange: { viewModel.setSpeed($0) })
        }
    }

    /// With no script the reading controls give way to this.
    var freestyleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Freestyle").cueFont(.subheadline, weight: .semibold)
                Text("Freestyle · Add a script anytime")
                    .cueFont(.caption)
                    .foregroundStyle(Palette.ink2)
            }
            Spacer()
            Button {
                viewModel.sheet = .addScript
            } label: {
                Label("Add script", systemImage: "plus")
            }
            .buttonStyle(.cuePrimary(.compact, expands: false))
            .disabled(viewModel.isRecording)
            .accessibilityIdentifier("prompter.addScriptButton")
        }
        .padding(.leading, 6)
        .frame(height: Metrics.hitTarget)
    }

    // MARK: - Microphone and setup

    /// The microphone first: its name is never squeezed for the setup's (owner, 02/11/2026: "MIC…").
    var audioPill: some View {
        AudioInputPill(isEnabled: viewModel.canChangeAudioInput) { viewModel.openAudioInput() }
            .layoutPriority(2)
    }

    /// The setup with the name of where it comes from, or, where the line has no room for that name, without it.
    var setupPill: some View {
        ViewThatFits(in: .horizontal) {
            setupSummary(showsSource: true)
            setupSummary(showsSource: false)
        }
        .layoutPriority(1)
    }

    private func setupSummary(showsSource: Bool) -> some View {
        SetupSummaryPill(
            summary: viewModel.captureSummary,
            source: viewModel.session.captureSource,
            isEnabled: viewModel.canChangeSetup,
            showsSource: showsSource,
            action: { viewModel.openRecordingSetup() }
        )
    }

    /// The two pills with their dot between, without a frame of their own.
    var hudPills: some View {
        HStack(spacing: 6) {
            audioPill
            Text("·")
                .hudFont()
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
            setupPill
        }
    }

    /// "● IPHONE MIC · 1080P 30 · 9:16 ›" as a line of its own; `stacked` (the accessibility text sizes, where one line holds neither): the
    /// microphone over the setup.
    @ViewBuilder
    func hudLine(stacked: Bool) -> some View {
        if stacked {
            VStack(spacing: 0) {
                audioPill
                setupPill
            }
            .frame(maxWidth: .infinity)
        } else {
            hudPills
                .frame(maxWidth: .infinity)
                .frame(height: 28)
        }
    }

    // MARK: - Capture

    var lastTakeButton: some View {
        LastTakeButton(viewModel: viewModel)
    }

    var cameraSettingsButton: some View {
        Button { viewModel.sheet = .camera } label: { Image(systemName: "slider.horizontal.3") }
            .glassIconButton()
            .disabled(viewModel.isRecording)
            .accessibilityLabel(Text("Camera settings"))
            .accessibilityIdentifier("prompter.cameraSettingsButton")
    }

    /// No microphone, no recording: the card above the panel says why.
    var recordButton: some View {
        RecordButton(isRecording: viewModel.isRecording, isCountingDown: viewModel.countdown != nil, followsTheTake: true) {
            Task { await viewModel.recordButtonTapped() }
        }
        .disabled(!audio.isMicrophoneAllowed && !viewModel.isRecording)
        .opacity(!audio.isMicrophoneAllowed && !viewModel.isRecording ? 0.4 : 1)
    }

    /// On a Mac, no back camera (`CameraLens.hasBackCameras`): nothing to switch to. The button keeps its place, hidden, so the record
    /// button stays in the middle of the row.
    @ViewBuilder
    var flipButton: some View {
        let button = Button { viewModel.flipCamera() } label: { Image(systemName: "arrow.triangle.2.circlepath.camera") }
            .glassIconButton()
            .disabled(viewModel.isRecording)
            .accessibilityLabel(Text("Switch camera"))
        if !CameraLens.hasBackCameras {
            button.hidden()
        } else {
            button
        }
    }

    var moreMenu: some View {
        RecorderMoreMenu(viewModel: viewModel)
    }
}
