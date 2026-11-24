//
//  OpenURLAction+AppSettings.swift
//  Cue Studio
//

import SwiftUI

extension OpenURLAction {
    /// Opens where the switch for `pane` is, where a permission said no: Cue's page in Settings, or the System Settings pane on a Mac
    /// (`AppSettingsLink`), Cue's page if that pane doesn't open.
    func openAppSettings(_ pane: SettingsPane) {
        guard let url = AppSettingsLink.url(for: pane) else { return }
        let fallback = AppSettingsLink.appPage.flatMap { $0 == url ? nil : $0 }
        self(url) { accepted in
            if !accepted, let fallback { self(fallback) }
        }
    }

    /// The Settings page of Cue's notifications; Notifications in System Settings on a Mac.
    func openNotificationSettings() {
        if ProcessInfo.processInfo.isiOSAppOnMac {
            openAppSettings(.notifications)
        } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            self(url)
        }
    }
}
