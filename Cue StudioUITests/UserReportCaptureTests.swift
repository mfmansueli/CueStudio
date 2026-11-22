//
//  UserReportCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// Pictures of the screens the owner reported on 6/10/2026 (the empty Scripts, the "+" sheets, My Cue Voice, Profile, Preview and Fine-tune), to look at
/// beside the rest of the app. Opt in with `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`; nothing is asserted beyond each screen opening.
@MainActor
final class UserReportCaptureTests: XCTestCase {
    /// Skips before the launch: without the folder nothing is pictured, and a launch and its walk would be spent for nothing.
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
    }

    func testScriptsEmptyAndTheCreationSheets() throws {
        let app = CueApp.launch(seeded: false)
        XCTAssertTrue(app.element("empty.promptCard").exists(within: 15))
        try shot(app, "u01_scripts-empty")
        app.buttons["scripts.newButton"].tap()
        XCTAssertTrue(app.element("newScript.import").exists(within: 5))
        try shot(app, "u02_new-sheet")
        app.element("newScript.import").tap()
        XCTAssertTrue(app.element("import.sheet").exists(within: 5))
        try shot(app, "u03_import")
        app.swipeDown(velocity: .fast)
        sleep(1)
        if !app.element("newScript.format").exists {
            app.buttons["scripts.newButton"].tap()
        }
        XCTAssertTrue(app.element("newScript.format").exists(within: 5))
        app.element("newScript.format").tap()
        XCTAssertTrue(app.element("format.confirm").exists(within: 5))
        try shot(app, "u04_format")
    }

    func testTheFormatChipAndMyCueVoiceOnTheCard() throws {
        let app = CueApp.launch(seeded: false)
        XCTAssertTrue(app.element("ideaCard.formatChip").exists(within: 15))
        app.element("ideaCard.formatChip").tap()
        sleep(1)
        try shot(app, "u05_dock-format")
        app.swipeDown(velocity: .fast)
        sleep(1)
        let voice = app.element("ideaCard.voiceChip")
        XCTAssertTrue(voice.exists(within: 5))
        voice.tap()
        sleep(1)
        try shot(app, "u06_voice-setup-1")
        // Each step: pick the first option, Continue, and capture the next one.
        // How scripts talk about them (nil) is optional: Continue as it is.
        for (index, prefix) in [(2, "voiceSetup.role."), (3, nil), (4, "voiceSetup.niche."), (5, "voiceSetup.audience.")] as [(Int, String?)] {
            if let prefix {
                let option = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT identifier CONTAINS %@", prefix, ".area.")).firstMatch
                guard option.exists(within: 3) else { break }
                option.tap()
            }
            let next = app.element("voiceSetup.saveButton")
            guard next.exists(within: 3) else { break }
            next.tap()
            try shot(app, "u06_voice-setup-\(index)")
        }
    }

    func testProfileEmptyPreviewAndVoicePage() throws {
        let app = CueApp.launch(seeded: true)
        let tab = app.cueTabBar.buttons["Profile"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        sleep(2)
        // Set up My Cue Voice with the first answer of each question, so Preview and the voice page have a voice to work on.
        let setUp = app.element("profile.setUpVoiceButton")
        XCTAssertTrue(setUp.exists(within: 5))
        setUp.tap()
        for prefix in ["voiceSetup.role.", nil, "voiceSetup.niche.", "voiceSetup.audience.", "voiceSetup.tone."] as [String?] {
            if let prefix {
                let option = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT identifier CONTAINS %@", prefix, ".area.")).firstMatch
                XCTAssertTrue(option.exists(within: 5), prefix)
                option.tap()
            }
            let next = app.element("voiceSetup.saveButton")
            XCTAssertTrue(next.exists(within: 3))
            next.tap()
        }
        sleep(2)
        try shot(app, "u07_profile-with-voice")
        let preview = app.element("profile.voicePreview")
        app.scroll(to: preview)
        preview.tap()
        XCTAssertTrue(app.element("voice.preview").exists(within: 5))
        try shot(app, "u09_profile-preview")
        let without = app.segmentedControls.buttons["Without"].firstMatch
        if without.exists {
            without.tap()
            try shot(app, "u10_profile-preview-without")
        }
        app.buttons["voice.preview.done"].tap()
        sleep(1)
        let edit = app.element("profile.editVoice")
        app.scroll(to: edit)
        edit.tap()
        sleep(2)
        try shot(app, "u11_edit-voice")
        let sends = app.element("voicePage.sends")
        app.scroll(to: sends)
        if sends.exists, sends.isHittable {
            sends.tap()
            sleep(2)
            try shot(app, "u12_what-cue-sends")
        }
    }

    func testProfileOfANewAccount() throws {
        let app = CueApp.launch(seeded: false, extraArguments: ["-uiTestUniverse", "newAccount"])
        let tab = app.cueTabBar.buttons["Profile"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        sleep(2)
        try shot(app, "u14_profile-new-account")
        // A new account has no name yet: its card asks to set the profile up.
        let edit = app.element("profile.setUpButton")
        if edit.exists(within: 3) {
            edit.tap()
            sleep(2)
            try shot(app, "u15_edit-profile")
        }
    }

    /// The Aa sheet over a recording: each tab's rows, to see where the reading line's slider is.
    func testThePrompterSettingsSheetOverARecording() throws {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        XCTAssertTrue(app.element("prompter.readingLineHandle").exists(within: 5))
        app.buttons["prompter.displayButton"].tap()
        XCTAssertTrue(app.element("settings.followVoice").exists(within: 5))
        // One picture per tab (Reading | Text | Window | Camera), the Window one scrolled once more (the reading line and the safe zone).
        for (index, tab) in ["Reading", "Text", "Window", "Camera"].enumerated() {
            app.segmentedControls["display.tabs"].buttons[tab].tap()
            try shot(app, "u20_prompter-sheet-\(index + 1)")
        }
        app.segmentedControls["display.tabs"].buttons["Window"].tap()
        // Along the left edge: the sliders' thumbs in the middle would take the drag.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.85))
        from.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.55)))
        try shot(app, "u20_prompter-sheet-5")
        if let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] {
            try app.debugDescription.write(toFile: path + "/prompter-sheet-hierarchy.txt", atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Helpers

    private func shot(_ app: XCUIApplication, _ name: String, wait: UInt32 = 1) throws {
        guard let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if wait > 0 { sleep(wait) }
        try app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
        // The hierarchy beside the picture, for `tools/contrast/audit.py`.
        try app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
    }
}
