//
//  TakeStageTag.swift
//  Cue Studio
//

import SwiftUI

/// The stage of a video as the step it waits for (6.2): "● PICK A TAKE ›", "● PUT TOGETHER ›", "● EDIT ›", "● POST ›", in the stage's colour,
/// a button that goes straight to that step (44 pt tall to the touch, the pill 24). "✦ SHARED" is done and leads nowhere. On a poster it sits on
/// its dark glass (`Palette.Takes.stageTag`) with a ring in the stage's colour; in a row of the list, on `surface2` with the stage's text colour.
struct TakeStageTag: View {
    let video: TakeVideo
    var onPoster = true
    /// Nil draws the tag without a button (the lifted card of the menu, a shared video).
    var action: (() -> Void)?

    var body: some View {
        if let action, video.stage != .shared {
            Button(action: action) { pill.padding(.vertical, 10).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(video.nextStep))
                .accessibilityIdentifier("takes.stageTag.\(video.id)")
        } else {
            pill
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(video.stage.sentence))
        }
    }

    private var isDone: Bool { video.stage == .shared }

    private var color: Color { onPoster ? video.stage.boardTint : video.stage.tint }

    private var pill: some View {
        HStack(spacing: 5) {
            if isDone {
                Text(verbatim: "✦").foregroundStyle(Palette.acc)
            } else {
                Circle().fill(color).frame(width: 5, height: 5)
            }
            Text(video.nextStep)
                .textCase(.uppercase)
                .lineLimit(1)
                // On a small poster a long step shrinks a little rather than lose letters.
                .minimumScaleFactor(0.7)
            if action != nil, !isDone {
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
            if onPoster, !isDone { Capsule().strokeBorder(color.opacity(0.5), lineWidth: 1) }
        }
    }
}
