//
//  RemoteControllerView.swift
//  Cue Studio
//

import SwiftUI

/// This device as the remote of a teleprompter on another one: play, pause, speed and moving
/// through the script, with what the teleprompter reports (script, progress, speed). Opens from a
/// scanned pairing code or a typed one.
struct RemoteControllerView: View {
    @Environment(RemoteControlService.self) private var remote
    @Environment(\.dismiss) private var dismiss

    private var status: RemoteStatus? { remote.teleprompterStatus }
    private var canControl: Bool { remote.isConnected && status?.scriptTitle != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 24)
            if remote.isConnected {
                scriptCard
            } else {
                searching
            }
            Spacer(minLength: 24)
            recordSection
            Spacer(minLength: 24)
            controls
        }
        .padding(EdgeInsets(top: 12, leading: Metrics.textGutter, bottom: 24, trailing: Metrics.textGutter))
        .background(Palette.bg.ignoresSafeArea())
        .task {
            // A remote on a stand must not go to sleep mid-take.
            ScreenAwake.shared.hold("remote")
        }
        .onDisappear {
            ScreenAwake.shared.release("remote")
        }
        // VoiceOver's escape does what ✕ does.
        .screenEscape(perform: close)
    }

    /// ✕: the link to the teleprompter ends, and the remote goes.
    private func close() {
        remote.disconnect()
        dismiss()
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            Button(action: close) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.cueIcon(.surface, diameter: 40))
            .accessibilityLabel(Text("Close remote"))
            .accessibilityIdentifier("remoteController.closeButton")
            Spacer()
            VStack(spacing: 2) {
                Text("Remote").cueFont(.headline, weight: .semibold)
                HStack(spacing: 6) {
                    ColorDot(color: remote.isConnected ? Palette.success : Palette.ink3, size: 6)
                    Text(remote.state.deviceName ?? remote.state.label)
                        .cueFont(.caption)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("remoteController.status")
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
    }

    private var searching: some View {
        VStack(spacing: 12) {
            if case .failed(let message) = remote.state {
                Image(systemName: "exclamationmark.triangle.fill")
                    .cueFont(.title)
                    .foregroundStyle(Palette.warnText)
                Text(message)
                    .cueFont(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView().controlSize(.large).tint(Palette.ink2)
                Text(remote.state.label).cueFont(.headline, weight: .semibold)
                Text("Keep both devices close, with Wi-Fi on.")
                    .cueFont(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var scriptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(status?.scriptTitle ?? String(localized: "Open a script on the teleprompter"))
                .cueFont(.title3, weight: .semibold)
                .foregroundStyle(status?.scriptTitle == nil ? Palette.ink2 : Palette.ink)
                .lineLimit(2)
            if let status, status.scriptTitle != nil {
                UsageMeter(fraction: status.progress, color: Palette.acc, height: 4, animated: true)
                HStack {
                    if status.isRecording {
                        // A take going on now ("Gravando"), not the Recording settings ("Gravação"): a key of its own (LOCALIZATION.md).
                        Label(String(inInterfaceLanguage: LocalizedStringResource("status.recording", defaultValue: "Recording")),
                              systemImage: "record.circle")
                            .foregroundStyle(Palette.record)
                    } else {
                        Text(status.isPlaying ? "Playing" : "Paused")
                            .foregroundStyle(Palette.ink2)
                    }
                    Spacer()
                    Text(status.followsVoice ? String(localized: "Voice Following") : status.speedLabel)
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink2)
                }
                .cueFont(.subheadline, weight: .semibold)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("remoteController.scriptCard")
    }

    // MARK: - Record

    /// The teleprompter's camera can record from here.
    private var canRecord: Bool { remote.isConnected && status?.canRecord == true }
    private var isTakeRunning: Bool { status?.isRecording == true || status?.isCountingDown == true }

    /// The big Record button, which becomes Stop while a take records (or cancels its countdown), the way the Apple Watch starts and ends
    /// one; under it the take's number and, recording, its time.
    private var recordSection: some View {
        VStack(spacing: 10) {
            RecordButton(isRecording: status?.isRecording == true, isCountingDown: status?.isCountingDown == true) {
                remote.send(isTakeRunning ? .stop : .record)
            }
            .disabled(!canRecord && !isTakeRunning)
            .opacity(canRecord || isTakeRunning ? 1 : 0.4)
            .accessibilityIdentifier("remoteController.record")
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(verbatim: takeLine(at: context.date))
                    .monoFont(size: 15, weight: .semibold)
                    .monospacedDigit()
                    .foregroundStyle(status?.isRecording == true ? Palette.ink : Palette.ink2)
            }
            .accessibilityIdentifier("remoteController.take")
        }
        .frame(maxWidth: .infinity)
    }

    /// The recorder's own title for the take ("TAKE 3"), and "TAKE 3 · 0:42" while it records (its time counts on from when the teleprompter
    /// last said it). A teleprompter from before it says only the number.
    private func takeLine(at date: Date) -> String {
        let take: String
        if let title = status?.takeTitle {
            take = title.uppercased(with: .interface)
        } else if let number = status?.takeNumber {
            take = String(localized: "TAKE \(number)")
        } else {
            return ""
        }
        guard status?.isRecording == true, let elapsed = status?.recordingElapsed else { return take }
        let since = remote.statusReceivedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0
        return take + " · " + DurationText.recording(Int(elapsed + since))
    }

    private var controls: some View {
        VStack(spacing: 22) {
            HStack {
                commandButton(.restart, systemImage: "arrow.up.to.line", variant: .surface, diameter: 56)
                Spacer()
                commandButton(.backward, systemImage: "chevron.backward.2", variant: .surface, diameter: 64)
                Spacer()
                commandButton(.togglePlay, systemImage: status?.isPlaying == true ? "pause.fill" : "play.fill", variant: .accent, diameter: 96)
                    .accessibilityLabel(Text(status?.isPlaying == true ? "Pause" : "Play"))
                Spacer()
                commandButton(.forward, systemImage: "chevron.forward.2", variant: .surface, diameter: 64)
                Spacer()
                Color.clear.frame(width: 56, height: 56)
            }
            HStack(spacing: 16) {
                commandButton(.slower, systemImage: "minus", variant: .surface, diameter: 56)
                VStack(spacing: 2) {
                    // As wide as its widest stop, so − and + never move under the thumb while the speed changes.
                    SteadyValueText(text: status?.speedLabel ?? "…", samples: SpeedScale.stops.map(SpeedScale.label(forMultiple:)), alignment: .center)
                        .cueFont(.title2, weight: .bold).monospacedDigit()
                    Text("Speed")
                        .cueFont(.caption)
                        .foregroundStyle(Palette.ink2)
                }
                .frame(minWidth: 80)
                .accessibilityElement(children: .combine)
                commandButton(.faster, systemImage: "plus", variant: .surface, diameter: 56)
            }
            .disabled(status?.followsVoice == true)
        }
        .disabled(!canControl)
    }

    private func commandButton(_ command: RemoteCommand, systemImage: String, variant: CueIconButtonStyle.Variant, diameter: CGFloat) -> some View {
        Button {
            remote.send(command)
        } label: {
            Image(systemName: systemImage)
        }
        .buttonStyle(.cueIcon(variant, diameter: diameter))
        .accessibilityLabel(Text(command.label))
        .accessibilityIdentifier("remoteController.\(command.rawValue)")
    }
}

#if DEBUG
#Preview {
    RemoteControllerView()
        .previewEnvironment()
}
#endif
