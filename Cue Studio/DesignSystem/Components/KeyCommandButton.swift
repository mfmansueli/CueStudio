//
//  KeyCommandButton.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// A screen's key on a hardware keyboard (← → on a card, Space on a video, Esc on a sheet), working without focus. Its title is how ⌘ held
/// lists it; a second key for the same action has none (nil), so the action isn't listed twice. Put it in a `background`, and leave it
/// out (or `isEnabled` false) while a sheet or a cover is over the screen: UIKit hands keys on to the screen that presented one.
///
/// Esc, the arrows, Home, Page Up and Page Down are keys the iPad keeps for itself (scrolling, focus) before SwiftUI's shortcuts see
/// them: those are held by UIKit (`PriorityKey`). Every other key is SwiftUI's, which leaves it to a text field that has the keyboard.
/// On a Mac every key is SwiftUI's: a UIKit key command of an iPad app shows in the Mac's menu bar, where choosing one is not safe
/// (`KeyCommandRouting`).
struct KeyCommandButton: View {
    let title: String?
    let key: KeyEquivalent
    var modifiers: EventModifiers = []
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Group {
            if let input = Self.priorityInput(for: key), !ProcessInfo.processInfo.isiOSAppOnMac {
                PriorityKey(input: input, modifiers: Self.flags(modifiers), title: title, isEnabled: isEnabled, action: action)
            } else {
                Button(action: action) {
                    if let title { Text(title) } else { EmptyView() }
                }
                .keyboardShortcut(isEnabled ? KeyboardShortcut(key, modifiers: modifiers) : nil)
                // `accessibilityHidden` alone left the button in the accessibility tree (seen 24/11/2026: a second "Play" in the review,
                // beside the real one): nothing stands for it there, and its key still works.
                .accessibilityRepresentation { Color.clear.accessibilityHidden(true) }
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// UIKit's name for a key the system keeps for itself; nil for any other.
    static func priorityInput(for key: KeyEquivalent) -> String? {
        let inputs: [Character: String] = [
            KeyEquivalent.escape.character: UIKeyCommand.inputEscape,
            KeyEquivalent.leftArrow.character: UIKeyCommand.inputLeftArrow,
            KeyEquivalent.rightArrow.character: UIKeyCommand.inputRightArrow,
            KeyEquivalent.upArrow.character: UIKeyCommand.inputUpArrow,
            KeyEquivalent.downArrow.character: UIKeyCommand.inputDownArrow,
            KeyEquivalent.home.character: UIKeyCommand.inputHome,
            KeyEquivalent.pageUp.character: UIKeyCommand.inputPageUp,
            KeyEquivalent.pageDown.character: UIKeyCommand.inputPageDown,
            KeyEquivalent.return.character: "\r",
        ]
        return inputs[key.character]
    }

    private static func flags(_ modifiers: EventModifiers) -> UIKeyModifierFlags {
        var flags: UIKeyModifierFlags = []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.option) { flags.insert(.alternate) }
        if modifiers.contains(.control) { flags.insert(.control) }
        return flags
    }
}
