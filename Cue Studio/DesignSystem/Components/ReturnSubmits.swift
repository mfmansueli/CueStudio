//
//  ReturnSubmits.swift
//  Cue Studio
//

import SwiftUI

/// A field that grows over several lines to show a whole sentence but holds one answer: Return submits it, as in a one-line field (a vertical
/// `TextField` would start a new line), and lines pasted into it are joined.
private struct ReturnSubmits: ViewModifier {
    @Binding var text: String
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .submitLabel(.done)
            .onSubmit(action)
            .onChange(of: text) { old, new in
                guard new.contains(where: \.isNewline) else { return }
                text = new.split(whereSeparator: \.isNewline).joined(separator: " ")
                if new.count == old.count + 1 { action() }
            }
    }
}

extension View {
    /// Return submits a `TextField` with a vertical axis instead of adding a line to it.
    func returnSubmits(_ text: Binding<String>, action: @escaping () -> Void) -> some View {
        modifier(ReturnSubmits(text: text, action: action))
    }
}
