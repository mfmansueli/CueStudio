//
//  PrompterKeyCommands.swift
//  Cue Studio
//

import SwiftUI

/// A hardware keyboard, a Bluetooth foot pedal or a presentation clicker drives the text, like the remote (`RemoteCommand`): pedals and
/// clickers send these keys. Space plays or pauses, ↓ / Page Down go three lines forward, ↑ / Page Up three back, → / ← change the speed, Home
/// goes back to the top. Recording stays on the red button, as with the remote. Invisible buttons: their shortcuts work without focus, and
/// ⌘ held lists each command once (Page Down and Page Up have no name of their own). On the iPad the menu bar's Prompter menu names and
/// carries the six main keys (`CueCommands`), so here the keys are unnamed. Leave it out while a sheet is over the recorder: UIKit
/// would hand it the keys (Space behind Aa).
struct PrompterKeyCommands: View {
    let perform: (RemoteCommand) -> Void

    /// The keys that name their command (the menu bar's, on the iPad).
    private static let named: [(KeyEquivalent, RemoteCommand)] = [
        (.space, .togglePlay), (.downArrow, .forward), (.upArrow, .backward), (.rightArrow, .faster), (.leftArrow, .slower), (.home, .restart),
    ]

    /// A second key for a command already named.
    private static let alternates: [(KeyEquivalent, RemoteCommand)] = [(.pageDown, .forward), (.pageUp, .backward)]

    private var keys: [(key: KeyEquivalent, command: RemoteCommand, isNamed: Bool)] {
        // With the menu bar, the arrows and Home are kept here too, unnamed: the iPad keeps them for itself before a menu's key sees them
        // (`KeyCommandButton`), and the menu still lists them.
        let named = KeyCommandRouting.menuBarCarriesKeys
            ? Self.named.filter { $0.0.character != " " }.map { ($0.0, $0.1, false) }
            : Self.named.map { ($0.0, $0.1, true) }
        return named + Self.alternates.map { ($0.0, $0.1, false) }
    }

    var body: some View {
        let keys = keys
        ZStack {
            ForEach(keys.indices, id: \.self) { index in
                let key = keys[index]
                KeyCommandButton(title: key.isNamed ? key.command.label : nil, key: key.key) { perform(key.command) }
            }
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
