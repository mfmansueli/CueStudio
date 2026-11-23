//
//  SettingsPaneTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where an Open Settings button goes (`AppSettingsLink`, `SettingsPane`): Cue's page in Settings on the iPhone and the iPad, the
/// System Settings pane with the switch on a Mac; and which Settings rows a Mac doesn't have (`SettingsEntry.isOffered`).
@MainActor
@Suite("Settings panes")
struct SettingsPaneTests {
    @Test func theIPhoneAndTheIPadOpenCuesPage() {
        for pane in SettingsPane.allCases {
            #expect(AppSettingsLink.url(for: pane, onMac: false) == AppSettingsLink.appPage)
        }
        #expect(AppSettingsLink.appPage?.absoluteString == "app-settings:")
    }

    @Test func aMacOpensThePaneWithTheSwitch() {
        let urls = Dictionary(uniqueKeysWithValues: SettingsPane.allCases.map { ($0, AppSettingsLink.url(for: $0, onMac: true)?.absoluteString ?? "") })
        #expect(urls[.camera] == "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
        #expect(urls[.microphone] == "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        #expect(urls[.speechRecognition] == "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
        #expect(urls[.photos] == "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")
        #expect(urls[.privacy] == "x-apple.systempreferences:com.apple.preference.security?Privacy")
        #expect(urls[.notifications]?.hasPrefix("x-apple.systempreferences:com.apple.preference.notifications?id=") == true)
        #expect(SettingsPane.notifications.macURL(bundleID: "com.cuestudioteleprompter")?.absoluteString.hasSuffix("id=com.cuestudioteleprompter") == true)
    }

    /// A Mac can't change Cue's icon, has no Settings › Cue › Language and no back camera to start with: those rows aren't there.
    @Test func aMacLeavesOutTheRowsItDoesntHave() {
        let missing = SettingsEntry.allCases.filter { !$0.isOffered(onMac: true) }
        #expect(Set(missing) == [.appIcon, .appLanguage, .startsWith])
        #expect(SettingsEntry.allCases.allSatisfy { $0.isOffered(onMac: false) })
        #expect(SettingsEntry.allCases.allSatisfy { $0.isOffered() })
    }
}
