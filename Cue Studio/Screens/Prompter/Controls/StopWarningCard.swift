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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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
            HStack(spacing: 8) {
                Button("Stop anyway", action: onStop)
                    .buttonStyle(.cueGlass())
                    .accessibilityIdentifier("prompter.stopAnywayButton")
                // "Keep recording" (owner, decision G of 17/12/2026: the camera canvas' words).
                Button("Keep recording", action: onKeepGoing)
                    .buttonStyle(.cuePrimary())
                    .accessibilityIdentifier("prompter.keepGoingButton")
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .background(Palette.warningCard, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).strokeBorder(Palette.glassBorder, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.5), radius: 25, y: 20)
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
