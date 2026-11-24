//
//  PriorityKeyBinding.swift
//  Cue Studio
//

import UIKit

/// One key of a screen, held by UIKit itself (`PriorityKey`): a `UIKeyCommand` that goes before the system's own use of the key (Esc, the
/// arrows, Return in a field), added to the window's root controller while the key is on, removed while
/// it is off, so the key does what the system would do then. When the key comes, it acts only if its screen is the one in front.
@MainActor
final class PriorityKeyBinding {
    let probe = PresentationProbe.Handle()
    private(set) var input = ""
    private(set) var modifiers: UIKeyModifierFlags = []
    private var title: String?
    private var isEnabled = false
    private var action: () -> Void = {}
    private weak var host: UIViewController?
    private var command: UIKeyCommand?

    func update(input: String, modifiers: UIKeyModifierFlags, title: String?, isEnabled: Bool, action: @escaping () -> Void) {
        self.action = action
        guard input != self.input || modifiers != self.modifiers || title != self.title || isEnabled != self.isEnabled else { return }
        self.input = input
        self.modifiers = modifiers
        self.title = title
        self.isEnabled = isEnabled
        reattach()
    }

    /// The view the key belongs to is now in the window `host` is the root of (nil: out of any window).
    func move(to host: UIViewController?) {
        guard host !== self.host else { return }
        detach()
        self.host = host
        reattach()
    }

    func detach() {
        if let command { host?.removeKeyCommand(command) }
        command = nil
    }

    /// Runs the action (just after the key) when this key's screen is the one in front; false when it isn't (the key then does nothing).
    func fire() -> Bool {
        guard isEnabled, probe.isFrontmost else { return false }
        // After the key's own handling: a sheet asked to close while UIKit still handles the key stays on screen.
        let action = action
        Task { @MainActor in action() }
        return true
    }

    private func reattach() {
        detach()
        guard isEnabled, let host, !input.isEmpty else { return }
        let command = UIKeyCommand(
            title: title ?? "", action: #selector(UIResponder.cuePriorityKey(_:)), input: input, modifierFlags: modifiers
        )
        command.wantsPriorityOverSystemBehavior = true
        if title == nil { command.attributes = .hidden }
        host.addKeyCommand(command)
        self.command = command
        PriorityKeyRegistry.register(self)
    }
}
