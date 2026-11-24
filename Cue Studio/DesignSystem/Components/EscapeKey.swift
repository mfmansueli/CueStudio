//
//  EscapeKey.swift
//  Cue Studio
//

import SwiftUI

/// Esc (and ⌘.) on a hardware keyboard does what the screen's way out does: a sheet's ×, the Logbook's Done, the consent's "Not now". An
/// invisible button, so its key works without focus and ⌘ held lists it. The key is always taken here, so it never reaches the screen
/// underneath, but it only acts when:
/// - no input method is composing text (Esc cancels the composition then, not the sheet: `TextComposition`);
/// - no other sheet is up over this one (UIKit hands keys on to the presenting screen: `PresentationProbe`);
/// - the screen holds no words that closing would lose (`isEnabled` false): Esc does nothing rather than throw them away.
struct EscapeKey: ViewModifier {
    let isEnabled: Bool
    let action: () -> Void

    @State private var probe = PresentationProbe.Handle()

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                PresentationProbe(handle: probe)
                // Esc itself (held by UIKit: `KeyCommandButton`), then ⌘. (`.cancelAction` is only that on the iPad), unlisted.
                KeyCommandButton(title: String(localized: "Close"), key: .escape, action: close)
                Button(action: close) { EmptyView() }
                    .keyboardShortcut(.cancelAction)
                    // Out of the accessibility tree, which `accessibilityHidden` alone doesn't do (`KeyCommandButton`).
                    .accessibilityRepresentation { Color.clear.accessibilityHidden(true) }
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }

    private func close() {
        if TextComposition.cancelIfComposing() { return }
        guard isEnabled, probe.isFrontmost else { return }
        action()
    }
}

extension View {
    /// Esc runs `action` (the screen's own way out); while `isEnabled` is false it is held and does nothing.
    func escapeKey(isEnabled: Bool = true, perform action: @escaping () -> Void) -> some View {
        modifier(EscapeKey(isEnabled: isEnabled, action: action))
    }
}
