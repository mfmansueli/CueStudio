//
//  StopWarningCard.swift
//  Cue Studio
//

import SwiftUI

/// Shown when stopping before the take reaches the monetization minimum.
struct StopWarningCard: View {
    let title: String
    let message: String
    let onStop: () -> Void
    let onKeepGoing: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if dynamicTypeSize.isAccessibilitySize {
                // The card sits over the controls, which keep their height while recording: at these sizes its words are taller than the
                // room it has. They scroll inside it, and the buttons stay whole, one over the other (they were cut to "Dete…" and "Segu…").
                ViewThatFits(in: .vertical) {
                    header
                    ScrollView { header }
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollIndicatorsFlash(onAppear: true)
                        // The title and the message's first line, at the first accessibility size (the card's largest): on a 390 × 844
                        // iPhone at the largest size the controls left the words 7 pt, and Record still had this much room below.
                        .frame(minHeight: 64)
                }
                VStack(spacing: 8) {
                    keepButton
                    stopButton
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                header
                // Side by side while both labels fit whole; otherwise one over the other, Keep recording first (owner, 02/11/2026: no label
                // is ever cut; "Detener de todos…" beside "Seguir grabando" on a 390 pt iPhone, French and Italian on an SE).
                ViewThatFits(in: .horizontal) {
                    FairShareLayout(spacing: 8) {
                        stopButton
                        keepButton
                    }
                    VStack(spacing: 8) {
                        keepButton
                        stopButton
                    }
                }
                // The row is as tall as its buttons (the layout would take all the height it is offered).
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .background(Palette.warningCard, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).strokeBorder(Palette.glassBorder, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.5), radius: 25, y: 20)
        // Two buttons one over the other past the first accessibility size would leave the words no room at all (as `ContinuationLine`).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "stopwatch")
                .cueFont(.body, weight: .semibold)
                .foregroundStyle(Palette.warnText)
                .frame(width: 36, height: 36)
                .background(Palette.warn.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).cueFont(.headline, weight: .semibold).monospacedDigit()
                Text(message).cueFont(.subheadline).foregroundStyle(Palette.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stopButton: some View {
        Button("Stop anyway", action: onStop)
            .buttonStyle(.cueGlass())
            .accessibilityIdentifier("prompter.stopAnywayButton")
    }

    /// "Keep recording" (owner, decision G of 17/12/2026: the camera canvas' words).
    private var keepButton: some View {
        Button("Keep recording", action: onKeepGoing)
            .buttonStyle(.cuePrimary())
            .accessibilityIdentifier("prompter.keepGoingButton")
    }
}

#if DEBUG
#Preview {
    StopWarningCard(
        title: "18s short of 1:00",
        message: "Creator Rewards only counts videos over one minute, and TikTok has other rules too.",
        onStop: {}, onKeepGoing: {}
    )
    .padding()
    .background(CameraFeedPlaceholder())
}
#endif
