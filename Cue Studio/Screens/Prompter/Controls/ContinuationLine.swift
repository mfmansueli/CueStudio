//
//  ContinuationLine.swift
//  Cue Studio
//

import SwiftUI

/// A quiet line over the recorder's controls while the text waits where Cue put it (`PlacedText`): what the text goes on with, and the way
/// back to the script's top, which is the ⤒ of the controls. Never a toast: one would take the place of a deleted take's Undo. Opaque, like
/// `StorageNotice`, so it reads over any picture from the camera.
struct ContinuationLine: View {
    let note: PlacedText
    let onBackToTheTop: () -> Void

    private var text: String {
        switch note {
        case .continues: String(localized: "Picking up where you stopped")
        case .missingPart: String(localized: "Picking up the part still to record")
        case .retake: String(localized: "From where this take started")
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { parts }
                .fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 0) { parts }
                .multilineTextAlignment(.center)
                .padding(.top, 10)
        }
        .padding(.horizontal, 16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        // The text isn't at the top any more, which only the screen says: VoiceOver hears it as the line comes.
        .onChange(of: note, initial: true) { AccessibilityNotification.Announcement(text).post() }
    }

    @ViewBuilder
    private var parts: some View {
        Text(text)
            .cueFont(.footnote, weight: .medium)
            .foregroundStyle(Palette.ink)
            .accessibilityIdentifier("prompter.continuation")
        Button(action: onBackToTheTop) {
            Text("Back to the top")
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.accText)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("prompter.continuation.backToTheTop")
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 20) {
        ContinuationLine(note: .continues) {}
        ContinuationLine(note: .missingPart) {}
        ContinuationLine(note: .retake) {}
        ContinuationLine(note: .missingPart) {}.dynamicTypeSize(.accessibility3)
    }
    .padding()
    .background(CameraFeedPlaceholder())
}
#endif
