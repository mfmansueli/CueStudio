//
//  ReviewKeyCommands.swift
//  Cue Studio
//

import SwiftUI

/// The take review on a hardware keyboard: Space plays or pauses (the tap on the video), ← and → go to the previous and the next take
/// (the swipe, the toolbar's arrows). Invisible buttons, so the keys work without focus. They act only while the review is the screen in
/// front: nothing presented over it (`PresentationProbe`) and nothing it holds open (`isEnabled`).
struct ReviewKeyCommands: View {
    let isPlaying: Bool
    let isEnabled: Bool
    let onTogglePlay: () -> Void
    let onPrevious: (() -> Void)?
    let onNext: (() -> Void)?

    @State private var probe = PresentationProbe.Handle()

    var body: some View {
        ZStack {
            PresentationProbe(handle: probe)
            KeyCommandButton(title: isPlaying ? String(localized: "Pause") : String(localized: "Play"), key: .space, isEnabled: isEnabled) {
                guard probe.isFrontmost else { return }
                onTogglePlay()
            }
            KeyCommandButton(title: String(localized: "Previous take"), key: .leftArrow, isEnabled: isEnabled && onPrevious != nil) {
                guard probe.isFrontmost else { return }
                onPrevious?()
            }
            KeyCommandButton(title: String(localized: "Next take"), key: .rightArrow, isEnabled: isEnabled && onNext != nil) {
                guard probe.isFrontmost else { return }
                onNext?()
            }
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
