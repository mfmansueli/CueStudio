//
//  TakeUpNextCard.swift
//  Cue Studio
//

import SwiftUI

/// What to do next in Takes (6.2): the video that has waited longest, with its poster, "UP NEXT · POST IT" and one button for the step (Share, Edit
/// or Pick; "Edit video" for a video in parts, which opens its review). The card opens the video; the button opens it at that step.
struct TakeUpNextCard: View {
    let next: TakePipeline.Next
    let onOpen: () -> Void
    let onAct: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.innerRadius, style: .continuous)
        // At the accessibility text sizes the action goes under the take: beside it, the title had room for a word.
        ReflowStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    poster
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: eyebrow)
                        Text(next.video.title)
                            .cueFont(15, weight: .semibold)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                            .truncationMode(.tail)
                            .accessibilityIdentifier("takes.next.title")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(verb), \(next.video.title)"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("takes.next")
            Button(action: onAct) {
                Text(actionTitle)
                    .cueFont(14, weight: .bold)
                    .foregroundStyle(Palette.accInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .frame(minHeight: 36)
                    .background(Palette.acc, in: Capsule())
                    .frame(minHeight: Metrics.hitTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("takes.next.action")
        }
        .monoFont(size: 10, weight: .semibold)
        .interfaceTracking(1)
        .foregroundStyle(Palette.acc)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 76)
        .background {
            ZStack {
                Palette.surface
                RadialGradient(
                    colors: [Palette.Takes.upNextGlow, .clear], center: UnitPoint(x: 0, y: 0.5), startRadius: 0, endRadius: 300
                )
            }
            .clipShape(shape)
        }
        .overlay(shape.strokeBorder(Palette.Takes.upNextRim, lineWidth: 0.5))
        .cardDepth(shape, edge: nil)
    }

    @ViewBuilder
    private var poster: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Group {
            if let best = next.video.best { TakeThumbnail(take: best) } else { Palette.surface2 }
        }
        .frame(width: 40, height: 56)
        .clipShape(shape)
    }

    /// "UP NEXT · POST IT"
    private var eyebrow: String {
        "\(String(localized: "Up next").uppercased()) · \(verb.uppercased())"
    }

    /// A video in parts not put together yet asks for that, not for an edit already started.
    private var verb: String {
        next.video.isApart ? String(localized: "Put your parts together") : next.stage.nextVerb ?? ""
    }

    private var actionTitle: String {
        if next.video.isInParts, next.stage == .edit { return String(localized: "Edit video") }
        switch next.stage {
        case .pick: String(localized: "Pick")
        case .edit: String(localized: "Edit")
        case .ready, .shared: String(localized: "Share")
        }
    }
}
