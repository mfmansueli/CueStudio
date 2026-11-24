//
//  ShareFlowPresentations.swift
//  Cue Studio
//

import SwiftUI

/// The one sheet of "Share to universe" (8.1): its content follows `flow.step`, so going from the networks to the explanation to a network's step is a
/// change of content, not a sheet leaving and another coming. The ✕ and a swipe down pause the queue (the Continue posting card picks it up).
struct ShareFlowPresentations: ViewModifier {
    @Bindable var flow: ShareFlow
    @Bindable var review: TakeReviewViewModel
    @State private var fitted: CGFloat = 460

    func body(content: Content) -> some View {
        content
            .onChange(of: flow.step) { old, new in
                guard old != nil, new != nil else { return }
                Haptics.selection()
                // The sheet's content changes in place: once the next step is in, VoiceOver starts on it.
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    AccessibilityNotification.ScreenChanged(nil).post()
                }
            }
            .cueSheet(isPresented: Binding(get: { flow.step != nil }, set: { if !$0 { flow.sheetDismissed() } })) {
                sheetContent
                    .cueSheetChrome()
                    // A step's own words (a reminder set, a network left for later) show in front of the sheet, not under it.
                    .toastHost(inSheet: true)
                    .presentationDetents(detents)
                    .presentationBackground(Palette.sheetNight)
                    .presentationDragIndicator(.visible)
                    .interactiveDismissDisabled(false)
                    .modifier(ExportPresentations(viewModel: review, isActive: true))
            }
    }

    /// The networks fill the sheet; every step after them is as tall as its content (the board's sheets are), and scrolls only when it can't fit.
    @ViewBuilder
    private var sheetContent: some View {
        if flow.step == .picker {
            stepView
        } else {
            ScrollView {
                stepView
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fitted = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var stepView: some View {
        Group {
            switch flow.step {
            case .picker?:
                if let take = review.take { ShareNetworkPicker(flow: flow, review: review, take: take) }
            case .options?:
                ShareExportOptions(review: review, edit: review.take?.edit, onBack: { flow.step = .picker })
            case .explainer?:
                ShareQueueExplainer(networks: flow.explainerNetworks) { flow.finishExplainer() }
            case .step(let network)?:
                if let queue = flow.queue {
                    ShareQueueStep(
                        flow: flow, queue: queue, network: network, route: review.route(for: network),
                        hasCaptions: flow.video?.hasCaptions ?? false, missingCaptions: flow.video?.missingCaptions
                    )
                }
            case .confirm(let network)?:
                if let queue = flow.queue { ShareQueueConfirm(flow: flow, queue: queue, network: network) }
            case nil:
                Color.clear
            }
        }
        .id(flow.step?.id)
        .transition(.opacity)
        .animation(.easeOut(duration: 0.25), value: flow.step)
    }

    private var detents: Set<PresentationDetent> {
        flow.step == .picker ? [.large] : [.height(min(fitted + Metrics.sheetBarHeight, 760)), .large]
    }
}
