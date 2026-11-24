//
//  PriorityKey.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// A screen's key that the system would otherwise keep for itself (Esc, the arrows, ⌘Return in a field: SwiftUI's `keyboardShortcut`
/// never gets them on the iPad), held by UIKit for as long as `isEnabled` (`PriorityKeyBinding`). `title` is how ⌘ held lists it; nil
/// keeps it out of the list.
struct PriorityKey: UIViewRepresentable {
    let input: String
    var modifiers: UIKeyModifierFlags = []
    let title: String?
    var isEnabled = true
    let action: () -> Void

    func makeCoordinator() -> PriorityKeyBinding {
        PriorityKeyBinding()
    }

    func makeUIView(context: Context) -> PriorityKeyAnchor {
        let view = PriorityKeyAnchor()
        view.binding = context.coordinator
        context.coordinator.probe.place(view)
        return view
    }

    func updateUIView(_ view: PriorityKeyAnchor, context: Context) {
        context.coordinator.update(input: input, modifiers: modifiers, title: title, isEnabled: isEnabled, action: action)
    }

    static func dismantleUIView(_ view: PriorityKeyAnchor, coordinator: PriorityKeyBinding) {
        coordinator.detach()
    }
}
