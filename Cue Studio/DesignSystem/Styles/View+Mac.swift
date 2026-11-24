//
//  View+Mac.swift
//  Cue Studio
//

import SwiftUI

/// What a Mac's pointer adds where Cue runs as an iPad app: a menu on a right-click, and a tool's name on hover. Only there: on
/// the iPhone and the iPad a context menu opens on holding (kept off the cards it would fight), and `help` would become a VoiceOver
/// hint repeating the label.
extension View {
    /// A menu on a right-click (or a click with two fingers, or with control), on a Mac only.
    @ViewBuilder
    func macContextMenu<MenuItems: View>(@ViewBuilder _ menuItems: () -> MenuItems) -> some View {
        if ProcessInfo.processInfo.isiOSAppOnMac {
            contextMenu(menuItems: menuItems)
        } else {
            self
        }
    }

    /// An icon's name in a tooltip under the pointer, on a Mac only.
    @ViewBuilder
    func macHelp(_ text: Text) -> some View {
        if ProcessInfo.processInfo.isiOSAppOnMac {
            help(text)
        } else {
            self
        }
    }
}
