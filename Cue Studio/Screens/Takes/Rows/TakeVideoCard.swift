//
//  TakeVideoCard.swift
//  Cue Studio
//

import SwiftUI

/// A video in the Takes grid (6.2): its best take as a poster with the step it waits for on top ("● POST ›", `TakeStageTag`), a ring in
/// the stage's colour, the title at the bottom and under it the platform and the day ("● TIKTOK · DEC 17"). Under the poster it says what it
/// holds and how long it plays, never both words: a quiet stack of two cards peeks above a video with several whole takes ("3 takes · 0:58"),
/// a thin strip of its parts runs under a video recorded in parts ("3 parts · 1 to record", `TakePartsStrip`). Every card keeps the same
/// height, stack or not. The first video carries its first star over the title when Takes lights it (`TakeFirstStarPill`, D4).
struct TakeVideoCard: View {
    let video: TakeVideo
    var showsFirstStar = false
    /// Takes lays the tag's button over the card (`TakeStageTag`), outside the card's own button; the lifted card of the menu draws it here.
    var drawsStageTag = true
    /// A reminder brought the creator to this video: outlined in the accent for a moment (`landingLight`).
    var isLit = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            posterCard
                .background(alignment: .top) { stack }
                .padding(.top, 10)
            footer
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityAddTraits(.isButton)
    }

    private var posterCard: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Color.clear
            .aspectRatio(177.0 / 270.0, contentMode: .fit)
            .overlay { poster }
            .overlay { shade }
            .overlay(alignment: .top) { topRow }
            .overlay(alignment: .bottomLeading) { bottom }
            .clipShape(shape)
            .overlay(shape.strokeBorder(video.stage.cardRing, lineWidth: 1))
            .cardDepth(shape, edge: nil)
            .landingLight(isLit, in: shape)
    }

    /// Two cards behind the poster's top edge, for whole takes to choose from.
    @ViewBuilder
    private var stack: some View {
        if video.takes.count > 1, !video.isInParts {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.Takes.stackFar)
                    .padding(.horizontal, 15).frame(height: 30).offset(y: -10)
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.Takes.stackNear)
                    .padding(.horizontal, 7).frame(height: 30).offset(y: -5)
            }
            .accessibilityHidden(true)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if video.isInParts { TakePartsStrip(segments: video.segments) }
            Text(video.contentsLabel)
                .cueFont(12.5, weight: .semibold)
                .foregroundStyle(Palette.ink2)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, minHeight: 29, alignment: .bottomLeading)
    }

    @ViewBuilder
    private var poster: some View {
        if let best = video.best {
            TakeThumbnail(take: best)
        }
    }

    private var shade: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.25), location: 0),
                .init(color: .clear, location: 0.25),
                .init(color: .clear, location: 0.5),
                .init(color: .black.opacity(0.85), location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var topRow: some View {
        if drawsStageTag {
            HStack(spacing: 6) {
                TakeStageTag(video: video)
                Spacer(minLength: 0)
            }
            .padding(8)
        }
    }

    private var bottom: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsFirstStar { TakeFirstStarPill(onPoster: true) }
            Text(video.title)
                .cueFont(14, weight: .bold)
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
            HStack(spacing: 5) {
                ColorDot(color: video.platform?.tint ?? Palette.Platform.neutral, size: 5)
                Text(hudText)
                    .textCase(.uppercase)
                    .lineLimit(1)
            }
            .monoFont(size: 10, weight: .semibold)
            .foregroundStyle(Palette.inkSoft)
        }
        .padding(10)
    }

    private var hudText: String {
        let platform = video.platform?.label ?? String(localized: "Freestyle")
        let date = video.dateLabel
        // Each piece isolated in Arabic (`BidiText`): the network stays beside its dot, as on the list's rows.
        return date.isEmpty ? platform : BidiText.list([platform, date])
    }

    private var accessibilityText: String {
        var parts = [video.title, video.stageSentence, hudText, video.takesLabel ?? video.contentsLabel]
        if showsFirstStar { parts.append(String(localized: "First star")) }
        return parts.joined(separator: ", ")
    }
}
