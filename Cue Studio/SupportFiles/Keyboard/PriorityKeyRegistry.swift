//
//  PriorityKeyRegistry.swift
//  Cue Studio
//

import UIKit

/// The keys held by UIKit (`PriorityKeyBinding`): a key that comes goes to the newest binding of it whose screen is in front.
@MainActor
enum PriorityKeyRegistry {
    private final class Entry {
        weak var binding: PriorityKeyBinding?
        init(_ binding: PriorityKeyBinding) { self.binding = binding }
    }

    private static var entries: [Entry] = []

    static func register(_ binding: PriorityKeyBinding) {
        entries.removeAll { $0.binding == nil || $0.binding === binding }
        entries.append(Entry(binding))
    }

    static func fire(input: String?, modifiers: UIKeyModifierFlags) {
        let bindings = entries.compactMap(\.binding).filter { $0.input == input && $0.modifiers == modifiers }
        for binding in bindings.reversed() where binding.fire() { return }
    }
}

extension UIResponder {
    /// Every `PriorityKeyBinding`'s command: UIKit sends it to the first responder, whichever it is, and the registry finds the binding.
    @objc func cuePriorityKey(_ sender: UIKeyCommand) {
        PriorityKeyRegistry.fire(input: sender.input, modifiers: sender.modifierFlags)
    }
}
