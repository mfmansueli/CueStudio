//
//  CueUniverseScreenshotTests.swift
//  Cue StudioUITests
//

import XCTest

/// Pictures of the v27 screens: Pick your best take, Settings › Personalize and Prompter, the teleprompter's rail, the export's
/// "Ready to travel" and the send-off. Only with `TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>`: what they check is checked by
/// `FreePlanUITests`, `PersonalizeUITests`, `SettingsUITests`, `StudioUITests` and `ShareToUITests`.
@MainActor
final class CueUniverseScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["CUE_SCREENSHOT_DIR"] != nil else {
            throw XCTSkip("Set TEST_RUNNER_CUE_SCREENSHOT_DIR to capture the v27 screens")
        }
        continueAfterFailure = false
    }

    func testPickYourBestTake() {
        let app = CueApp.launch(seeded: true)
        CueApp.openTake(app)
        app.element("review.takeLabel").tap()
        app.buttons["Suggest best"].tap()
        XCTAssertTrue(app.element("pick.sheet").exists(within: 5))
        capture(app, "pick-1-scanning")
        XCTAssertTrue(app.element("pick.bestBadge").exists(within: 5))
        sleep(3)
        capture(app, "pick-2-picked")
        XCTAssertTrue(app.buttons["pick.recordAgain"].exists && app.buttons["pick.use"].exists)
    }

    func testPersonalizeAndPrompterSettings() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestSky", "serene"])
        app.cueTabBar.buttons["Settings"].tap()
        XCTAssertTrue(app.element("settings.recording").exists(within: 10))
        capture(app, "settings-1-home")
        var personalize = app.element("settings.personalize")
        for _ in 0..<4 where !(personalize.exists && personalize.isHittable) { app.swipeUp() }
        personalize = app.element("settings.personalize")
        XCTAssertTrue(personalize.exists(within: 5))
        personalize.tap()
        XCTAssertTrue(app.element("settings.appIcon").exists(within: 5))
        capture(app, "settings-2-personalize")
        // Default is the icon lit (the others open with videos shared), Serene the sky.
        XCTAssertTrue(app.buttons["settings.appIcon.standard"].exists(within: 5))
        XCTAssertTrue(app.buttons["settings.appIcon.standard"].isSelected)
        XCTAssertTrue(app.buttons["settings.starrySky.serene"].isSelected)
        app.navigationBars.buttons.firstMatch.tap()
        app.element("settings.prompter").tap()
        XCTAssertTrue(app.element("settings.followVoice").exists(within: 5))
        capture(app, "settings-3-prompter")
        app.swipeUp()
        capture(app, "settings-4-prompter-more")
    }

    /// Studio has no camera, so the text, the rail and the label show in the simulator.
    func testTheStudioRail() {
        let app = CueApp.launch(seeded: true)
        app.openStudio(titled: "Oat & Co. · sponsored read")
        XCTAssertTrue(app.element("prompter.sectionRail").exists(within: 10))
        capture(app, "prompter-1-studio-rail")
        app.buttons["prompter.playButton"].tap()
        sleep(3)
        capture(app, "prompter-2-studio-playing")
    }

    /// "Ready to travel", then the networks, a network's step and the send-off.
    func testReadyToTravelAndTheSendOff() {
        // Ending the share sheet hands back to the networks' sheet only with real animations (ShareToUITests.openShare).
        let app = CueApp.launch(seeded: true, sampleVideo: true, animations: true, extraArguments: ["-uiTestFakeShareSheet"])
        CueApp.openTake(app)
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10))
        share.tap()
        XCTAssertTrue(app.element("shareFlow.start").exists(within: 120))
        capture(app, "ready-1-networks")
        app.buttons["shareFlow.start"].tap()
        // The export saves to Photos first: on a fresh Simulator iOS asks for access once.
        XCTAssertTrue(waitAllowingPhotos(for: app.element("shareFlow.step"), timeout: 30), "No first network step after the export")
        capture(app, "ready-2-step")
        app.buttons["shareFlow.send"].tap()
        // Real animations: the share sheet slides up and away at the system's own pace, slower on a busy Mac.
        XCTAssertTrue(app.buttons["debug.share.complete"].exists(within: 20), "The share sheet didn't open")
        app.buttons["debug.share.complete"].tap()
        XCTAssertTrue(app.element("shareFlow.confirm").exists(within: 20), "No question whether it was posted")
        capture(app, "ready-3-posted-question")
        app.buttons["shareFlow.live"].tap()
        XCTAssertTrue(app.element("sendoff.sheet").exists(within: 20))
        sleep(4)
        capture(app, "sendoff-1-on-its-way")
    }

    // MARK: - Helpers

    private func capture(_ app: XCUIApplication, _ name: String) {
        try? ScreenFolder.save(app, "v27-\(name)")
    }
}
