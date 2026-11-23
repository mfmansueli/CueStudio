//
//  AppSettingsLink.swift
//  Cue Studio
//

import UIKit

/// Where an Open Settings button goes: Cue's page in the Settings app on the iPhone and the iPad, and on a Mac the pane of System
/// Settings that has the switch (`SettingsPane`). Views use `OpenURLAction.openAppSettings(_:)`; this is for a button that leaves a
/// view model (a toast's "Settings").
enum AppSettingsLink {
    /// Cue's page in Settings: every switch on the iPhone and the iPad; where a Mac's pane falls back to if it doesn't open.
    static var appPage: URL? { URL(string: UIApplication.openSettingsURLString) }

    /// Where `pane` is on this device.
    static func url(for pane: SettingsPane, onMac: Bool = ProcessInfo.processInfo.isiOSAppOnMac) -> URL? {
        onMac ? pane.macURL(bundleID: Bundle.main.bundleIdentifier ?? "") : appPage
    }

    static func open(_ pane: SettingsPane) {
        guard let url = url(for: pane) else { return }
        let fallback = appPage.flatMap { $0 == url ? nil : $0 }
        UIApplication.shared.open(url) { opened in
            if !opened, let fallback { UIApplication.shared.open(fallback) }
        }
    }
}
