//
//  ContinuationLine.swift
//  Cue Studio
//

import SwiftUI

/// A quiet line over the recorder's controls while the text waits where Cue put it (`PlacedText`), or says where a video recorded in parts
/// stands (`CameraPartsNote`, with the parts' strip): what the text goes on with, Redo this part, the way back to the script's top (the ⤒ of
/// the controls, from part 2 on) and, once every part is in, Done · Edit video · N parts. Never a toast: one would take the place of a deleted
/// take's Undo. Opaque, like `StorageNotice`, so it reads over any picture from the camera.
struct ContinuationLine: View {
    let note: PlacedText?
    var partsNote: CameraPartsNote?
    var parts: PartsInCamera?
    let onBackToTheTop: () -> Void
    var onRedo: () -> Void = {}
    var onDone: () -> Void = {}
    /// The part's take, during the first voyage: a first video stopped inside the script stays on the camera, and this is where its review is.
    var onWatch: (() -> Void)?

    private var text: String {
        switch partsNote {
        case .partIn(let part): return String(localized: "Part \(part) is in.")
        case .redone(let part): return String(localized: "Part \(part) redone. The first try stays in Takes.")
        case .allIn(let count): return String(localized: "All \(count) parts are in.")
        case nil: break
        }
        switch note {
        case .continues: return String(localized: "Picking up where you stopped")
        case .missingPart: return String(localized: "Picking up the part still to record")
        case .retake, nil: return String(localized: "From where this take started")
        }
    }

    private var detail: String? {
        switch partsNote {
        case .partIn(let part): String(localized: "Next: Part \(part + 1), right where the text is.")
        case .allIn: String(localized: "Edit them into one video, or record another try.")
        case .redone, nil: nil
        }
    }

    var body: some View {
        Group {
            if let partsNote { partsCard(partsNote) } else { placedLine }
        }
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        // Over the controls, which take most of the screen at the accessibility sizes: past the first of them the card's lines pushed Record
        // under the screen's edge (German, Spanish and Danish at the largest size on a 390 × 844 iPhone; English for All 3 parts are in).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        // The text isn't at the top any more, which only the screen says: VoiceOver hears it as the line comes.
        .onChange(of: text, initial: true) { AccessibilityNotification.Announcement(text).post() }
    }

    private var placedLine: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { placedParts }
                .fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 0) { placedParts }
                .multilineTextAlignment(.center)
                .padding(.top, 10)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var placedParts: some View {
        message
        backToTheTop
    }

    private func partsCard(_ partsNote: CameraPartsNote) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let parts { PartsStrip(parts: parts).padding(.bottom, 4) }
            message
            if let detail {
                Text(detail)
                    .cueFont(.footnote)
                    .foregroundStyle(Palette.ink2)
                    // Wraps rather than lose its end ("Next: Part 2, right w…" at the accessibility sizes): the card grows by a line.
                    .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { partsActions(partsNote) }
                VStack(alignment: .leading, spacing: 0) { partsActions(partsNote) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The card takes the height its words need; the reading area gives way above it (`cardTop`).
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func partsActions(_ partsNote: CameraPartsNote) -> some View {
        if case .allIn(let count) = partsNote {
            action(String(localized: "Done") + " · " + String(localized: "Edit video · \(count) parts"), id: "prompter.continuation.done", run: onDone)
        } else {
            action(String(localized: "Redo this part"), id: "prompter.continuation.redo", run: onRedo)
            if let onWatch { action(String(localized: "Watch"), id: "prompter.continuation.watch", run: onWatch) }
            // Part 1 has nothing before it: the top is where it started.
            if (partsNote.part ?? 0) > 1 { backToTheTop }
        }
    }

    private var message: some View {
        Text(text)
            .cueFont(.footnote, weight: .medium)
            .foregroundStyle(Palette.ink)
            .accessibilityIdentifier("prompter.continuation")
    }

    private var backToTheTop: some View {
        action(String(localized: "Back to the top"), id: "prompter.continuation.backToTheTop", run: onBackToTheTop)
    }

    private func action(_ title: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title)
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.accText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

#if DEBUG
#Preview {
    let parts = PartsInCamera(spans: [0..<40, 40..<90], wordCount: 160, isWhole: false)
    VStack(spacing: 20) {
        ContinuationLine(note: .continues) {}
        ContinuationLine(note: .continues, partsNote: .partIn(2), parts: parts) {}
        ContinuationLine(note: nil, partsNote: .allIn(3), parts: PartsInCamera(spans: [0..<40, 40..<90, 90..<160], wordCount: 160, isWhole: true)) {}
        ContinuationLine(note: .continues, partsNote: .redone(2), parts: parts) {}.dynamicTypeSize(.accessibility3)
    }
    .padding()
    .background(CameraFeedPlaceholder())
}
#endif
