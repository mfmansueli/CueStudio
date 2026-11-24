//
//  ScreenEscape.swift
//  Cue Studio
//

import SwiftUI

/// VoiceOver's escape (a two-finger Z; Switch Control's and Full Keyboard Access's too) does what the screen's way out does. The screen becomes
/// an accessibility container and the escape is its action: VoiceOver asks the focused element first and then each container around it, so a
/// container nearer the focus (an editor panel, a take's review inside the recorder) answers before this one.
///
/// Every full-screen cover gets one that closes it (`CuePresentation`, `CoverEscape.dismisses`); a screen whose way out is more than closing (the
/// recorder never during a take, the editor's Back, a cover that asks before discarding) is presented with `CoverEscape.screenDecides` and puts its
/// own here, so a cover never has two.
struct ScreenEscape: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape, action)
    }
}

extension View {
    /// VoiceOver's escape runs `action`, the screen's own way out (`ScreenEscape`).
    func screenEscape(perform action: @escaping () -> Void) -> some View {
        modifier(ScreenEscape(action: action))
    }
}
