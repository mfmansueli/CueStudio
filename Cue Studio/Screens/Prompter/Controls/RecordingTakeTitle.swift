//
//  RecordingTakeTitle.swift
//  Cue Studio
//

import SwiftUI

/// What the Selfie navigation bar says about the take while it records, beside the REC pill: "Take 4" ("Freestyle · Take 4" with no script,
/// "Part 2" in a video recorded in parts)
/// and, when the platform has a minimum, the time left to it under it. The setup and the network stay off the bar while recording (owner,
/// 11/11/2026: too much at once). On Liquid Glass of its own, the REC pill's neighbour; where the bar has little room (`RecordingBarLayout`)
/// the words shrink a little rather than run under the clock.
struct RecordingTakeTitle: View {
    let viewModel: PrompterViewModel

    var body: some View {
        VStack(spacing: 1) {
            Text(viewModel.recordingTitle)
                .cueFont(.footnote, weight: .semibold)
                .lineLimit(1)
                .minimumScaleFactor(Self.smallestScale)
            if let chip = viewModel.monetizationChip {
                Text(chip)
                    .cueFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.accText)
                    .lineLimit(1)
                    .minimumScaleFactor(Self.smallestScale)
            }
        }
        // The recording item hides the bar's shared glass (the REC pill is red), so this has its own, tinted like the control sheet's: without
        // it the words are lost over the picture, and clear glass over a white wall read 2:1.
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .glassEffect(.regular.tint(Palette.Camera.controlGlass), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("prompter.recordingTitle")
    }

    /// How small the words may get before they are cut, on the narrowest bar.
    private static let smallestScale: CGFloat = 0.75
}
