//
//  TakePartsStrip.swift
//  Cue Studio
//

import SwiftUI

/// The thin strip under a video recorded in parts (6.2): a segment for each part, as long as it plays, and a dashed one for each stretch still
/// to record, in the script's order. Past eight it is one strip (the label beside it says "12 parts"). The words beside it say the same:
/// VoiceOver reads those.
struct TakePartsStrip: View {
    let segments: [TakeVideo.Segment]

    private static let most = 8
    private static let gap: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            if segments.count > Self.most {
                Capsule().fill(Palette.ink2)
            } else {
                let total = max(segments.reduce(0) { $0 + max($1.seconds, 0.1) }, 0.1)
                let room = max(proxy.size.width - Self.gap * CGFloat(max(segments.count - 1, 0)), 0)
                HStack(spacing: Self.gap) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        piece(segment).frame(width: room * CGFloat(max(segment.seconds, 0.1) / total))
                    }
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func piece(_ segment: TakeVideo.Segment) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        if segment.isMissing {
            shape.strokeBorder(Palette.ink2, style: StrokeStyle(lineWidth: 1.25, dash: [3, 2]))
        } else {
            shape.fill(Palette.ink2)
        }
    }
}
