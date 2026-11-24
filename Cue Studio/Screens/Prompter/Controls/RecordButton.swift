//
//  RecordButton.swift
//  Cue Studio
//

import SwiftUI

/// White ring with a red center that turns into a stop square while recording.
///
/// With `followsTheTake` (the recorder's own), VoiceOver is taken to it the moment a take starts, so the creator hears "Stop recording" and
/// stands on the way to end it: the countdown's numbers, which had the attention, are gone. Already on it, VoiceOver hears "Recording".
/// Voice Control answers to the word it shows ("Record", "Stop") as well as the whole name.
struct RecordButton: View {
    let isRecording: Bool
    let isCountingDown: Bool
    var followsTheTake = false
    let action: () -> Void

    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(Color.white, lineWidth: 4)
                RoundedRectangle(cornerRadius: isRecording ? 8 : innerSize / 2, style: .continuous)
                    .fill(Palette.record)
                    .frame(width: innerSize, height: innerSize)
            }
            .frame(width: 78, height: 78)
            .contentShape(Circle())
            .animation(.spring(duration: 0.25), value: isRecording)
            .animation(.spring(duration: 0.25), value: isCountingDown)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(isRecording ? "Stop recording" : (isCountingDown ? "Cancel countdown" : "Record")))
        .accessibilityInputLabels(inputLabels)
        .accessibilityIdentifier("prompter.recordButton")
        .accessibilityFocused($isFocused)
        .onChange(of: isRecording) { _, recording in
            guard followsTheTake, recording else { return }
            if isFocused {
                AccessibilityNotification.Announcement(
                    String(inInterfaceLanguage: LocalizedStringResource("status.recording", defaultValue: "Recording"))
                ).post()
            } else {
                isFocused = true
            }
        }
    }

    /// What Voice Control answers to: the name, then the shorter word a creator says ("Stop", "Cancel").
    private var inputLabels: [Text] {
        if isRecording { return [Text("Stop recording"), Text("Stop")] }
        if isCountingDown { return [Text("Cancel countdown"), Text("Cancel")] }
        return [Text("Record")]
    }

    private var innerSize: CGFloat {
        if isRecording { return 30 }
        return isCountingDown ? 54 : 62
    }
}

#if DEBUG
#Preview {
    HStack(spacing: 30) {
        RecordButton(isRecording: false, isCountingDown: false, action: {})
        RecordButton(isRecording: true, isCountingDown: false, action: {})
    }
    .padding()
    .background(Color.black)
}
#endif
