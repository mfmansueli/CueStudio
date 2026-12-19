//
//  ShareNetworkPicker.swift
//  Cue Studio
//

import SwiftUI

/// 8.1 · Share to universe: the thumbnail and title, "✓ CLEAN FILE FOR EVERY NETWORK · NO WATERMARKS", the networks with a check each, **Also save to
/// Photos**, and **Share to {n} networks** with what it costs under it. **Other apps** closes the list of networks: the system share sheet, for
/// anywhere else. Below, what the export is made with (captions and quality), as before.
struct ShareNetworkPicker: View {
    @Bindable var flow: ShareFlow
    @Bindable var review: TakeReviewViewModel
    let take: Take

    @Environment(FirstVoyageService.self) private var voyage
    @Environment(ToastService.self) private var toast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The script's network is one of the list, so it came ticked.
    private var scriptNetworkIsTicked: Bool {
        take.platform.map { ShareNetworkLine.networks.contains(ShareDestination($0)) } ?? false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // The title, and Export options named with the quality the file is made in (D11): it opens without guessing at a bare icon.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Text("Share to universe").cueFont(.headline, weight: .semibold)
                        Spacer(minLength: 0)
                        optionsButton
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Share to universe").cueFont(.headline, weight: .semibold)
                        optionsButton
                    }
                }
                header
                // The first voyage's last step, when there is a choice to make: with the script's network already ticked, the button below
                // is the whole step (the step still counts once the video is shared, `FirstVoyageService`).
                VoyageInPlaceTip(step: .share, place: .share, isAllowed: !scriptNetworkIsTicked) { isDone in
                    VoyageTipCard(
                        step: .share, title: VoyageStep.share.tipTitle(network: take.platform?.label),
                        message: VoyageStep.share.tipMessage(network: take.platform?.label), isDone: isDone,
                        onClose: closeVoyageTip
                    )
                }
                GroupedCard(background: Palette.surface2, radius: 22) {
                    ForEach(Array(ShareNetworkLine.networks.enumerated()), id: \.element) { index, network in
                        if index > 0 { Divider().padding(.leading, 56) }
                        ShareNetworkRow(
                            network: network, line: line(for: network), isPicked: flow.isPicked(network),
                            isFromScript: take.platform == network.platform
                        ) { flow.toggle(network) }
                    }
                    Divider().padding(.leading, 56)
                    ShareOtherAppsRow { Task { await flow.shareToOtherApps() } }
                }
                GroupedCard(background: Palette.surface2, radius: 22) {
                    Toggle("Also save to Photos", isOn: $flow.alsoSavesToPhotos)
                        .tint(Palette.success)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 56)
                        .accessibilityIdentifier("shareFlow.saveToPhotos")
                }
                Button { Task { await flow.start() } } label: {
                    HStack(spacing: 8) {
                        if flow.isStarting { ProgressView().tint(Palette.accInk) }
                        Text(flow.startTitle)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.cuePrimary(.large))
                .shineSweep(interval: 4.8)
                .disabled(!flow.canStart)
                .accessibilityIdentifier("shareFlow.start")
                if let cost = flow.costLine {
                    Text(cost.text)
                        .cueFont(.footnote)
                        .foregroundStyle(cost.isWarning ? Palette.warnText : Palette.ink2)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("shareFlow.cost")
                }
            }
            .padding(EdgeInsets(top: 4, leading: Metrics.gutter, bottom: 20, trailing: Metrics.gutter))
        }
        .scrollIndicators(.hidden)
    }

    /// "Options · 1080p" (or "· 4K", or "· 606×1080" when the format's crop makes the file smaller): the sliders, named, with what the file is.
    /// They open as the sheet's next step, with ‹ Back.
    private var optionsButton: some View {
        Button { flow.step = .options } label: {
            Label(String(localized: "Options · \(review.outputSizeLabel(for: review.take?.edit))"), systemImage: "slider.horizontal.3")
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
        }
        .buttonStyle(.cueGlass(.compact, expands: false))
        // Its own width; at the accessibility text sizes at most the screen's, on two lines if it needs them.
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        .accessibilityIdentifier("shareFlow.options")
    }

    /// ✕ on the first voyage's tip: it hides the guide, so a toast says so, with Undo.
    private func closeVoyageTip() {
        withAnimation(.smooth(duration: 0.25)) { voyage.closeTip(.share, at: .share) }
        guard voyage.isHidden else { return }
        toast.showGuideHidden { [voyage] in
            _ = withAnimation(.smooth(duration: 0.25)) { voyage.undoHiding() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            TakeThumbnail(take: take)
                .frame(width: 40, height: 70)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(take.scriptTitle).cueFont(19, weight: .semibold).lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                Text("✓ CLEAN FILE FOR EVERY NETWORK · NO WATERMARKS")
                    .monoFont(size: 10, weight: .semibold).interfaceTracking(0.6).foregroundStyle(Palette.successText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
    }

    /// "9:16 · 0:52 FITS", or how far off it is, or past the network's maximum.
    private func line(for network: ShareDestination) -> String {
        let seconds = take.edit?.editedDuration ?? take.duration
        let preset = review.preset(for: network.platform)
        return ShareNetworkLine.text(
            for: network, aspect: take.outputAspect.label, isVertical: take.outputAspect == .portrait, seconds: seconds,
            ideal: preset.idealRange, maximum: preset.maximum
        )
    }
}
