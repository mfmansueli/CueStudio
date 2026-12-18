//
//  ScriptEndTipHost.swift
//  Cue Studio
//

import SwiftUI
import TipKit

/// Where the review shows `ScriptEndTip`, above its bottom bar: TipKit decides that it shows once (as the app's other tip,
/// `VoiceQuestionTipHost`), in Cue's tip form (`ScriptEndTipViewStyle`). It waits while the first voyage's own tip for the review (Pick)
/// is on screen, so one tip speaks at a time. With Reduce Motion it only fades, and VoiceOver hears it arrive.
struct ScriptEndTipHost: View {
    /// Above the review's bottom bar, where its other card sits (`ContinuePostingCard`).
    static let reviewBarClearance: CGFloat = 104

    let onOpen: () -> Void

    @Environment(FirstVoyageService.self) private var voyage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tip = ScriptEndTip()

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 0)
            if !voyage.showsTip(for: .pick) {
                TipView(tip)
                    .tipViewStyle(ScriptEndTipViewStyle(onOpen: open))
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("scriptEnd.tip")
            }
        }
        .task {
            for await status in tip.statusUpdates where status == .available {
                AccessibilityNotification.Announcement(String(localized: "Tip: \(String(localized: "Cue stops when your script ends"))")).post()
            }
        }
    }

    private func open() {
        tip.invalidate(reason: .actionPerformed)
        onOpen()
    }
}
