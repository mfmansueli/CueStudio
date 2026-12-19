//
//  TakeStageTag.swift
//  Cue Studio
//

import SwiftUI

/// The stage of a video as the step it waits for (6.2): "● PICK A TAKE ›", "● PUT TOGETHER ›", "● EDIT ›", "● POST ›", in the stage's colour,
/// a button that goes straight to that step (44 pt tall to the touch, the pill 24); "● SAVED ›" for a finished video only saved, whose next step
/// is to post it. "✦ SHARED" is done and leads nowhere; a row of the list says where too, "✦ SHARED · TIKTOK", as much as fits
/// (`TakeVideo.rowTagLabels`). On a poster it sits on its dark glass (`Palette.Takes.stageTag`) with a ring in the stage's colour; in a row of the
/// list, on `surface2` with the stage's text colour.
struct TakeStageTag: View {
    let video: TakeVideo
    var onPoster = true
    /// Nil draws the tag without a button (the lifted card of the menu, a shared video).
    var action: (() -> Void)?

    var body: some View {
        if let action, video.hasStep {
            Button(action: action) { pill.padding(.vertical, Self.touchInset).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(video.nextStep))
                .accessibilityHint(video.isOnlySaved ? Text("Share") : Text(verbatim: ""))
                .accessibilityIdentifier("takes.stageTag.\(video.id)")
        } else {
            // As much room as a step's button takes, so every tag sits at the same height; only the lifted poster places its own.
            pill
                .padding(.vertical, onPoster && action == nil ? 0 : Self.touchInset)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(video.stageSentence))
        }
    }

    /// Over and under the 24 pt pill: 44 pt to the touch.
    private static let touchInset: CGFloat = 10

    private var color: Color { onPoster ? video.stage.boardTint : video.stage.tint }

    @ViewBuilder
    private var pill: some View {
        let labels = onPoster ? [video.nextStep] : video.rowTagLabels
        if labels.count > 1 {
            ViewThatFits(in: .horizontal) {
                ForEach(labels, id: \.self) { pill($0) }
            }
        } else {
            pill(labels.first ?? video.nextStep)
        }
    }

    private func pill(_ label: String) -> some View {
        HStack(spacing: 5) {
            if video.hasStep {
                Circle().fill(color).frame(width: 5, height: 5)
            } else {
                Text(verbatim: "✦").foregroundStyle(Palette.acc)
            }
            Text(label)
                .textCase(.uppercase)
                .lineLimit(1)
                // On a small poster a long step shrinks a little rather than lose letters.
                .minimumScaleFactor(0.7)
            if action != nil, video.hasStep {
                Image(systemName: "chevron.forward").font(.fixed(8, weight: .bold))
            }
        }
        .monoFont(size: 10, weight: .bold)
        .interfaceTracking(0.5)
        .foregroundStyle(color)
        .padding(.leading, 8)
        .padding(.trailing, 7)
        .frame(minHeight: 24)
        .background(onPoster ? Palette.Takes.stageTag : Palette.surface2, in: Capsule())
        .overlay {
            if onPoster, video.hasStep { Capsule().strokeBorder(color.opacity(0.5), lineWidth: 1) }
        }
    }
}
