//
//  ShareQueueExplainer.swift
//  Cue Studio
//

import SwiftUI

/// 8.1 · Posting to {n} networks: the three things that happen, the order of the networks still to post, and **Start with {network}**. Shown the
/// first two times a queue has two or more networks.
struct ShareQueueExplainer: View {
    let networks: [ShareDestination]
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Posting to \(networks.count) networks").cueFont(.headline, weight: .semibold).frame(maxWidth: .infinity)
            point(1, title: "Cue sends your video", detail: "Straight to the app, or through the share sheet. The post text is copied.")
            point(2, title: "You post there", detail: "Paste the text, pick the cover, tap Post.")
            point(3, title: "Tap ◀ Cue Studio to come back", detail: "Top left of the screen. Cue takes you to the next network.")
            HStack(spacing: 8) {
                ForEach(Array(networks.enumerated()), id: \.element) { index, network in
                    if index > 0 { Image(systemName: "chevron.forward").cueFont(.caption2, weight: .bold).foregroundStyle(Palette.ink3) }
                    Text(network.platform.label.uppercased())
                        .monoFont(size: 10.5, weight: .semibold).interfaceTracking(0.8).foregroundStyle(Palette.ink)
                        .padding(.horizontal, 12).padding(.vertical, 4).frame(minHeight: 28)
                        .background(Palette.surface3, in: Capsule())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Palette.surface2, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            Button(action: onStart) {
                Text("Start with \(networks.first?.platform.label ?? "")").frame(maxWidth: .infinity)
            }
            .buttonStyle(.cuePrimary(.large))
            .accessibilityIdentifier("shareFlow.explainerStart")
        }
        .padding(EdgeInsets(top: 4, leading: Metrics.gutter, bottom: 20, trailing: Metrics.gutter))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shareFlow.explainer")
    }

    private func point(_ number: Int, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .monoFont(size: 13, weight: .bold).foregroundStyle(Palette.accText)
                .frame(width: 32, height: 32)
                .background(Palette.accWashFaint, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).cueFont(17, weight: .semibold).foregroundStyle(Palette.ink)
                Text(detail).cueFont(.subheadline).foregroundStyle(Palette.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
