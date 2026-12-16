//
//  FilterChip.swift
//  Cue Studio
//

import SwiftUI

/// Selectable capsule used for filters and single-choice rows. Use as a `Button` label. Selected is
/// the white chip with black text (near-black with white text in light), never yellow: yellow is
/// the screen's one action.
struct FilterChip: View {
    var label: String
    var isSelected: Bool
    var dotColor: Color?
    var systemImage: String?
    var height: CGFloat = Metrics.chipHeight
    /// The creator's own sentence, shown whole over as many lines as it takes; a name Cue wrote stays on one line.
    var wraps = false

    private var shape: AnyShape {
        wraps ? AnyShape(RoundedRectangle(cornerRadius: height / 2, style: .continuous)) : AnyShape(Capsule())
    }

    var body: some View {
        HStack(spacing: 7) {
            if let dotColor { ColorDot(color: dotColor) }
            if let systemImage { Image(systemName: systemImage).cueFont(.footnote, weight: .semibold) }
            Text(label)
        }
        .cueFont(.subheadline, weight: isSelected ? .semibold : .medium)
        .lineLimit(wraps ? nil : 1)
        .multilineTextAlignment(.leading)
        // A safety net: screens put chips in a horizontal scroll or stack them, so a name is never cut (owner, 02/11/2026).
        .minimumScaleFactor(wraps ? 1 : 0.8)
        .padding(.horizontal, 14)
        .padding(.vertical, wraps ? 7 : 0)
        .frame(height: wraps ? nil : height)
        .frame(minHeight: height)
        .foregroundStyle(isSelected ? Palette.chipOnInk : Palette.ink)
        .background(isSelected ? Palette.chipOn : Palette.fill, in: shape)
        .contentShape(shape)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    HStack {
        FilterChip(label: "All", isSelected: true)
        FilterChip(label: "TikTok", isSelected: false, dotColor: Palette.Platform.tikTok)
    }
    .padding()
    .background(Palette.bg)
}
#endif
