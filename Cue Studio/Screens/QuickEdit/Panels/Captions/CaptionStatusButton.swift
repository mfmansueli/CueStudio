//
//  CaptionStatusButton.swift
//  Cue Studio
//

import SwiftUI

/// The small capsule at the end of a status line of Captions: Stop while it works, Try again when it may work next time.
struct CaptionStatusButton: View {
    let label: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(.footnote, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Palette.fill, in: Capsule())
                .frame(minHeight: Metrics.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
