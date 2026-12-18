//
//  PartsStrip.swift
//  Cue Studio
//

import SwiftUI

/// The video's parts in a thin strip, each as wide as its share of the script (`PartsInCamera`): a solid piece for a part recorded, a dashed one
/// for words still to record. Decorative beside the words that say the same (`ContinuationLine`), so VoiceOver skips it.
struct PartsStrip: View {
    let parts: PartsInCamera

    var body: some View {
        GeometryReader { proxy in
            let gaps = CGFloat(max(0, parts.segments.count - 1)) * 3
            HStack(spacing: 3) {
                ForEach(parts.segments) { segment in
                    let width = max(4, (proxy.size.width - gaps) * parts.share(of: segment))
                    if segment.isRecorded {
                        Capsule().fill(Palette.ink).frame(width: width)
                    } else {
                        Capsule()
                            .strokeBorder(Palette.ink2, style: StrokeStyle(lineWidth: 1.25, dash: [3, 2]))
                            .frame(width: width)
                    }
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
        .accessibilityIdentifier("prompter.partsStrip")
    }
}
