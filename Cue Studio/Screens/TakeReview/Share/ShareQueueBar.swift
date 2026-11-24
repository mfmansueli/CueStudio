//
//  ShareQueueBar.swift
//  Cue Studio
//

import SwiftUI

/// The bar of a queue (8.1): one segment per network, yellow for the one being posted, green for the ones that went live, grey for the rest.
/// Yellow and green are close in grey and to red-green colour blindness: with Differentiate Without Color on, the one being posted is also
/// taller (over the bar's line, so nothing around it moves). "2 OF 3" above says where the queue is to VoiceOver.
struct ShareQueueBar: View {
    let items: [ShareQueueItem]
    let current: ShareDestination?

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in
                Capsule()
                    .fill(color(for: item))
                    .frame(height: isCurrent(item) && differentiateWithoutColor ? 7 : 3)
                    .animation(.easeOut(duration: 0.3), value: color(for: item))
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }

    private func isCurrent(_ item: ShareQueueItem) -> Bool {
        item.state != .posted && item.network == current
    }

    private func color(for item: ShareQueueItem) -> Color {
        if item.state == .posted { return Palette.success }
        return item.network == current ? Palette.acc : Palette.fill
    }
}
