//
//  KeyCommandRouting.swift
//  Cue Studio
//

import UIKit

/// Where a hardware keyboard's commands live. On the iPad the menu bar (`CueCommands`) names them and carries their keys, so a screen
/// doesn't bind the same key again (it would be listed twice, and the two could disagree on when it works). On the iPhone the menu bar
/// doesn't exist, and on a Mac the iPad app's custom menu commands crashed it when chosen (`-[_UIEditMenuInteractionMenuController
/// propertyList]: unrecognized selector`, Apple's forums 703810 and 724027, never fixed there and not verifiable here): there the screens
/// keep their own invisible key buttons, which are safe on the Mac.
enum KeyCommandRouting {
    /// The iPad's menu bar carries the commands.
    static var menuBarCarriesKeys: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && !ProcessInfo.processInfo.isiOSAppOnMac
    }
}
