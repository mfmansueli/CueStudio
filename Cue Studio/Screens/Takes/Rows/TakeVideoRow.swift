//
//  TakeVideoRow.swift
//  Cue Studio
//

import SwiftUI

/// One video in the Takes list: its best take's thumbnail in the take's own frame, the title, then the platform, the day and what it holds
/// ("TikTok · Dec 17 · 3 takes"), and chips for its stage and edit. The first video's first star leads the chips when Takes
/// lights it (`TakeFirstStarPill`, D4).
struct TakeVideoRow: View {
    let video: TakeVideo
    var showsFirstStar = false
    /// The tag's step ("PICK A TAKE ›"): nil draws the tag without a button.
    var onStep: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        HStack(spacing: 14) {
            if let best = video.best { thumbnail(best) }
            VStack(alignment: .leading, spacing: 4) {
                Text(video.title)
                    .cueFont(16, weight: .medium)
                    // Two lines; four at the accessibility text sizes, where two hold a few words.
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                    .foregroundStyle(Palette.ink)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    ColorDot(color: video.platform?.tint ?? Palette.Platform.neutral, size: 6)
                    // The network's name, then the day and what it holds, in the layout's direction.
                    Text(verbatim: BidiText.list(details, rightToLeft: layoutDirection == .rightToLeft))
                }
                .cueFont(.footnote)
                .foregroundStyle(Palette.ink2)
                // With the biggest text the line wraps instead of ending in "…".
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                chips
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.ink3)
        }
        .padding(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 14))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        // Voice Control answers to the video's title alone.
        .accessibilityInputLabels([Text(verbatim: video.title)])
        .accessibilityAddTraits(.isButton)
        // The tag's step, which the row's one element hides.
        .accessibilityActions {
            if let onStep, video.hasStep {
                Button(video.isOnlySaved ? String(localized: "Share") : video.nextStep, action: onStep)
            }
        }
    }

    private func thumbnail(_ take: Take) -> some View {
        let size = Self.thumbnailSize(for: take.aspect)
        return TakeThumbnail(take: take)
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .frame(width: 72, height: 112)
            .background(Palette.Takes.thumbnailWell, in: RoundedRectangle(cornerRadius: Metrics.fieldRadius, style: .continuous))
            .overlay(alignment: .topLeading) {
                if take.isBest, video.offersBest {
                    Image(systemName: "star.fill")
                        .font(.fixed(10, weight: .bold))
                        .foregroundStyle(Palette.accInk)
                        .frame(width: 20, height: 20)
                        .background(Palette.acc, in: Circle())
                        .padding(5)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                // The video's length: a video in parts plays all of them, not only the part it is shown through.
                Text(DurationText.clock(video.duration ?? take.duration))
                    .cueFont(.caption2, weight: .semibold).monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .frame(minHeight: 18)
                    // A badge on a thumbnail of fixed size: it follows the text size up to a point.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .background(Palette.Takes.durationBadge, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(5)
            }
    }

    @ViewBuilder
    private var chips: some View {
        FlowLayout(spacing: 5, lineSpacing: 5) {
            if showsFirstStar { TakeFirstStarPill(onPoster: false) }
            TakeStageTag(video: video, onPoster: false, action: onStep)
            if video.isEdited {
                chip(String(localized: "Edited"), foreground: Palette.infoText, background: Palette.infoSoft)
            }
        }
        .padding(.top, 2)
    }

    private func chip(_ text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .cueFont(.caption, weight: .semibold)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: 22)
            .background(background, in: Capsule())
    }

    /// The frame of the video inside the 72 × 112 well, as in the design.
    static func thumbnailSize(for aspect: AspectRatio) -> CGSize {
        switch aspect {
        case .portrait: CGSize(width: 63, height: 112)
        case .vertical: CGSize(width: 72, height: 90)
        case .square: CGSize(width: 72, height: 72)
        case .landscape: CGSize(width: 72, height: 41)
        }
    }

    /// "TikTok", "Dec 17", "3 parts · 1 to record" (the thumbnail says how long).
    private var details: [String] {
        [video.platform?.label ?? String(localized: "Freestyle"), video.dateLabel, video.holdsLabel].filter { !$0.isEmpty }
    }

    private var accessibilityText: String {
        var parts = [video.title, video.stageSentence] + details + [video.duration.map(DurationText.clock)].compactMap { $0 }
        if video.isEdited { parts.append(String(localized: "Edited")) }
        if showsFirstStar { parts.append(String(localized: "First star")) }
        return parts.joined(separator: ", ")
    }
}
