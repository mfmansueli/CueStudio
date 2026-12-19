//
//  RecorderUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The recorder (v29 · 5.2, v30 bar) with a stand-in camera (`-uiTestDemoCamera`: the Simulator has none): the whole bar when idle, one row
/// while recording and a tap that brings the whole bar back (Studio is in `StudioUITests`).
/// `TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>` saves a picture of each state.
@MainActor
final class RecorderUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// v30: while a take records, the REC pill and its clock take the start of the navigation bar, and the controls gather into one row (the
    /// mode switch and the reading controls fold away); a tap on the picture brings them all back for a few seconds (`SelfieControlSheet`).
    func testSelfieShowsTheWholeBarThenOneRowWhileRecordingAndATapBringsItBack() throws {
        let app = launchRecorder()
        XCTAssertFalse(app.element("prompter.recordingBadge").exists)
        XCTAssertFalse(app.element("prompter.showControlsArea").exists)
        let scrollMode = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch
        XCTAssertTrue(scrollMode.buttons["Voice"].exists && scrollMode.buttons["Steady"].exists)
        try capture(app, "5.2_idle")

        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 12), "REC and the clock are in the bar")
        XCTAssertTrue(app.element("prompter.showControlsArea").exists(within: 5), "the controls gather into one row")
        // Folded away with the reading controls: out of sight and out of reach (asked once the bar stopped moving: an element halfway out has
        // no point to tap, and the question itself fails).
        app.buttons["prompter.recordButton"].waitUntilStill()
        let voice = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons["Voice"]
        XCTAssertTrue(voice.matches(NSPredicate(format: "exists == false OR hittable == false"), within: 3), "the mode switch goes with the reading controls")
        try capture(app, "5.2_recording_row")

        // A tap on the screen brings the whole bar back for a few seconds; then it is one row again.
        app.element("prompter.showControlsArea").tap()
        XCTAssertTrue(voice.matches(NSPredicate(format: "exists == true AND hittable == true"), within: 3), "the tap didn't bring the controls back")
        try capture(app, "5.2_recording_peek")
        XCTAssertTrue(app.element("prompter.showControlsArea").exists(within: 8))

        app.buttons["prompter.recordButton"].tap()
        // A take stopped inside the script is a part: no minute asked for, the camera stays and the review is a tap away. One read to
        // the end of a TikTok script under a minute asks first.
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if stopAnyway.exists(within: 3) { stopAnyway.tap() }
        app.openReviewOfTheNewTake()
        XCTAssertTrue(app.buttons["review.shareButton"].exists(within: 20) || app.element("review.takeLabel").exists(within: 20))
    }

    /// The text box opens near the top of the screen, under the lens, not in the middle of it.
    func testTheBoxOpensNearTheTop() throws {
        let app = launchRecorder()
        let box = app.element("prompter.text")
        XCTAssertTrue(box.exists(within: 5))
        XCTAssertLessThan(box.frame.minY, app.frame.height * 0.25, "the box starts in the top quarter")
        XCTAssertLessThan(box.frame.midY, app.frame.height * 0.5, "its middle is above the middle of the screen")
        try capture(app, "5.2_box_top")
    }

    // MARK: - Helpers

    private func capture(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, name)
    }

    private func launchRecorder() -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        return app
    }
}
