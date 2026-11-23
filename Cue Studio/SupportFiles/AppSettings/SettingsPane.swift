//
//  SettingsPane.swift
//  Cue Studio
//

import Foundation

/// What an Open Settings button is about. On the iPhone and the iPad each one opens Cue's page in Settings, which has every
/// permission (`AppSettingsLink`). On a Mac, where Cue runs as an iPad app, Cue's page in Settings has only Touch Alternatives:
/// the switches are in System Settings, so the button opens the pane that has the one it is about.
nonisolated enum SettingsPane: CaseIterable, Sendable {
    case camera, microphone, speechRecognition, photos, notifications
    /// No one permission (Privacy & AI data › Permissions): Privacy & Security.
    case privacy

    /// The System Settings pane on a Mac. Apple doesn't document these addresses, so a pane that doesn't open falls back to Cue's
    /// page (`AppSettingsLink`). Measured from Cue on macOS 27.2.1 (23/11/2026).
    func macURL(bundleID: String) -> URL? {
        switch self {
        case .camera: Self.privacy("Privacy_Camera")
        case .microphone: Self.privacy("Privacy_Microphone")
        case .speechRecognition: Self.privacy("Privacy_SpeechRecognition")
        case .photos: Self.privacy("Privacy_Photos")
        case .privacy: Self.privacy("Privacy")
        case .notifications: URL(string: "x-apple.systempreferences:com.apple.preference.notifications?id=\(bundleID)")
        }
    }

    private static func privacy(_ anchor: String) -> URL? {
        URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
    }
}
