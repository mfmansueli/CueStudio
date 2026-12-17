//
//  TakeVideoCard.swift
//  Cue Studio
//

import SwiftUI

/// A video in the Takes grid (6.2): its best take as a poster with the stage on top ("● READY", and "×3" when it has several takes), a ring in the
/// stage's colour, the title at the bottom and under it the platform and length ("● TIKTOK · 1:02"). The first video carries its first star over
/// the title when Takes lights it (`TakeFirstStarPill`, D4).
struct TakeVideoCard: View {
    let video: TakeVideo
    var showsFirstStar = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Color.clear
            .aspectRatio(177.0 / 270.0, contentMode: .fit)
            .overlay { poster }
            .overlay { shade }
            .overlay(alignment: .top) { topRow }
            .overlay(alignment: .bottomLeading) { bottom }
            .clipShape(shape)
            .overlay(shape.strokeBorder(video.stage.cardRing, lineWidth: 1))
            .cardDepth(shape, edge: nil)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilityText))
            .accessibilityAddTraits(.isButton)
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

    private var topRow: some View {
        HStack(spacing: 6) {
            TakeStageBadge(stage: video.stage)
            Spacer(minLength: 0)
            if video.takes.count > 1 {
                Text("×\(video.takes.count)")
                    .monoFont(size: 10, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .frame(minHeight: 22)
                    .background(Palette.Takes.posterPill, in: Capsule())
            }
        }
        .padding(8)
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
        guard let duration = video.duration else { return platform }
        return platform + " · " + DurationText.clock(duration)
    }

    private var accessibilityText: String {
        var parts = [video.title, video.stage.sentence, hudText]
        if let label = video.takesLabel { parts.append(label) }
        if showsFirstStar { parts.append(String(localized: "First star")) }
        return parts.joined(separator: ", ")
    }
}
